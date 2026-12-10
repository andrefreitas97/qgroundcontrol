/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "EelTagTracker.h"

#include <QtCore/QDateTime>
#include <QtCore/QVariantMap>
#include <QtCore/QtMath>

#include <algorithm>
#include <cstring>
#include <limits>

namespace {
const double kNaN = std::numeric_limits<double>::quiet_NaN();
}

EelTagModel::EelTagModel(const EelTagTracker* tracker, QObject* parent)
    : QAbstractListModel(parent)
    , _tracker          (tracker)
{
}

int EelTagModel::rowCount(const QModelIndex& parent) const
{
    return parent.isValid() ? 0 : _tracker->_order.count();
}

QVariant EelTagModel::data(const QModelIndex& index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= _tracker->_order.count()) {
        return QVariant();
    }
    const auto it = _tracker->_tags.constFind(_tracker->_order[index.row()]);
    if (it == _tracker->_tags.constEnd()) {
        return QVariant();
    }
    const EelTagTracker::Tag& t = it.value();
    switch (role) {
    case TagRole:           return t.id;
    case HitsRole:          return t.hits;
    case FirstMsRole:       return t.firstMs;
    case LastMsRole:        return t.lastMs;
    case LastPeakRole:      return t.lastPeak;
    case BestPeakRole:      return t.bestPeak;
    case LocatedPeakRole:   return t.locatedPeak;
    case FreqRole:          return t.freq;
    case CoordinateRole:    return QVariant::fromValue(t.coordinate);
    case HasCoordinateRole: return t.coordinate.isValid();
    default:                return QVariant();
    }
}

QHash<int, QByteArray> EelTagModel::roleNames() const
{
    return {
        { TagRole,           "tag" },
        { HitsRole,          "hits" },
        { FirstMsRole,       "firstMs" },
        { LastMsRole,        "lastMs" },
        { LastPeakRole,      "lastPeak" },
        { BestPeakRole,      "bestPeak" },
        { LocatedPeakRole,   "locatedPeak" },
        { FreqRole,          "freq" },
        { CoordinateRole,    "coordinate" },
        { HasCoordinateRole, "hasCoordinate" },
    };
}

// ---------------------------------------------------------------------------

EelTagTracker::EelTagTracker(QObject* parent)
    : QObject       (parent)
    , _noise        (kNaN)
    , _model        (new EelTagModel(this, this))
    , _pendingPeak  (kNaN)
    , _pendingFreq  (kNaN)
{
    _noDataTimer.setSingleShot(true);
    _noDataTimer.setInterval(kNoDataMs);
    connect(&_noDataTimer, &QTimer::timeout, this, [this]() {
        if (_receiving) {
            _receiving = false;
            emit receivingChanged();
        }
    });
}

void EelTagTracker::_rowChanged(int id)
{
    const int row = _order.indexOf(id);
    if (row >= 0) {
        const QModelIndex index = _model->index(row);
        emit _model->dataChanged(index, index);
    }
}

qint64 EelTagTracker::_nowMs() const
{
    return QDateTime::currentMSecsSinceEpoch();
}

QGeoCoordinate EelTagTracker::_position() const
{
    return _positionProvider ? _positionProvider() : QGeoCoordinate();
}

void EelTagTracker::setShowOnMap(bool show)
{
    if (show != _showOnMap) {
        _showOnMap = show;
        emit showOnMapChanged();
    }
}

void EelTagTracker::handleNamedValue(const char* rawName, double value)
{
    // Cheap reject for the other custom values
    if (rawName[0] != 'R' || rawName[1] != 'F' || rawName[2] != '_') {
        return;
    }
    char nameBuf[11];
    memcpy(nameBuf, rawName, 10);
    nameBuf[10] = '\0';
    const QByteArray name = QByteArray(nameBuf).trimmed();

    if (qIsNaN(value) || qIsInf(value)) {
        return;
    }

    const qint64 now = _nowMs();
    if (name == "RF_NOISE") {
        _setAvailable();
        if (!(_noise == value)) {
            _noise = value;
            emit noiseChanged();
        }
    } else if (name == "RF_TAG") {
        _setAvailable();
        _handleTag(value, now);
    } else if (name == "RF_PEAK") {
        _setAvailable();
        _handlePeak(value, now);
    } else if (name == "RF_FREQ") {
        _setAvailable();
        _handleFreq(value, now);
    }
}

// Called for every RF_ value: available latches true, receiving stays true while values keep arriving
void EelTagTracker::_setAvailable()
{
    if (!_available) {
        _available = true;
        emit availableChanged();
    }
    _noDataTimer.start();
    if (!_receiving) {
        _receiving = true;
        emit receivingChanged();
    }
}

void EelTagTracker::_handleTag(double value, qint64 now)
{
    const int id = qRound(value);

    // The Pi sends RF_TAG = 0 when no tag is detected: not a detection. Drop any peak / frequency
    // received for it, and do not attach the ones that follow to the previous tag.
    if (id <= 0) {
        _pendingPeak = kNaN;
        _pendingFreq = kNaN;
        _burstTag    = -1;
        return;
    }

    const bool isNew = !_tags.contains(id);
    Tag& tag = _tags[id];
    if (isNew) {
        tag.id       = id;
        tag.firstMs  = now;
        tag.lastPeak = kNaN;
        tag.bestPeak = kNaN;
        tag.locatedPeak = kNaN;
        tag.freq     = kNaN;
    }
    tag.hits++;
    tag.lastMs = now;

    // Peak / frequency of this ping that arrived just before the tag ID
    _burstHasPeak = false;
    _burstHasFreq = false;
    const QGeoCoordinate here = _position();     // invalid when the GPS is not good enough
    if (!qIsNaN(_pendingPeak) && now - _pendingPeakMs <= kBurstMs) {
        tag.lastPeak = _pendingPeak;
        _applyPeak(tag, _pendingPeak, here);
        _burstHasPeak = true;
    } else {
        tag.lastPeak = kNaN;    // not received (yet) for this ping
        if (qIsNaN(tag.locatedPeak) && here.isValid()) {
            tag.coordinate = here;  // no located peak yet: latest located detection
        }
    }
    if (!qIsNaN(_pendingFreq) && now - _pendingFreqMs <= kBurstMs) {
        tag.freq = _pendingFreq;
        _burstHasFreq = true;
    }
    _pendingPeak = kNaN;
    _pendingFreq = kNaN;

    _burstTag = id;
    _burstMs  = now;
    _lastTag  = id;
    _lastDetectionMs = now;

    // Most recently heard first: a new tag is inserted at the top, a known one moved there
    if (isNew) {
        _model->beginInsertRows(QModelIndex(), 0, 0);
        _order.prepend(id);
        _model->endInsertRows();
    } else {
        const int row = _order.indexOf(id);
        if (row > 0) {
            _model->beginMoveRows(QModelIndex(), row, row, QModelIndex(), 0);
            _order.move(row, 0);
            _model->endMoveRows();
        }
        _rowChanged(id);
    }

    emit tagDetected(id);
    emit tagsChanged();
}

void EelTagTracker::_applyPeak(Tag& tag, double peak, const QGeoCoordinate& here)
{
    if (qIsNaN(tag.bestPeak) || peak > tag.bestPeak) {
        tag.bestPeak = peak;
    }
    // Only a ping heard with a good position can move the marker
    if (here.isValid() && (qIsNaN(tag.locatedPeak) || peak > tag.locatedPeak)) {
        tag.locatedPeak = peak;
        tag.coordinate  = here;
    }
}

void EelTagTracker::_handlePeak(double value, qint64 now)
{
    // Peak of the ping whose tag ID just arrived
    if (_burstTag >= 0 && !_burstHasPeak && now - _burstMs <= kBurstMs && _tags.contains(_burstTag)) {
        Tag& tag = _tags[_burstTag];
        tag.lastPeak = value;
        _applyPeak(tag, value, _position());
        _burstHasPeak = true;
        _rowChanged(_burstTag);
        emit tagsChanged();
        return;
    }
    // Otherwise it belongs to the next tag ID
    _pendingPeak   = value;
    _pendingPeakMs = now;
}

void EelTagTracker::_handleFreq(double value, qint64 now)
{
    if (_burstTag >= 0 && !_burstHasFreq && now - _burstMs <= kBurstMs && _tags.contains(_burstTag)) {
        _tags[_burstTag].freq = value;
        _burstHasFreq = true;
        _rowChanged(_burstTag);
        emit tagsChanged();
        return;
    }
    _pendingFreq   = value;
    _pendingFreqMs = now;
}

QVariantList EelTagTracker::tags() const
{
    QVariantList out;
    for (const int id : _order) {
        const Tag& t = _tags[id];
        QVariantMap m;
        m["tag"]      = t.id;
        m["hits"]     = t.hits;
        m["firstMs"]  = t.firstMs;
        m["lastMs"]   = t.lastMs;
        m["lastPeak"] = t.lastPeak;
        m["bestPeak"] = t.bestPeak;
        m["locatedPeak"] = t.locatedPeak;
        m["freq"]     = t.freq;
        m["coordinate"] = QVariant::fromValue(t.coordinate);
        m["hasCoordinate"] = t.coordinate.isValid();
        out.append(m);
    }
    return out;
}

void EelTagTracker::clear()
{
    _model->beginResetModel();
    _tags.clear();
    _order.clear();
    _model->endResetModel();
    _lastTag         = -1;
    _lastDetectionMs = 0;
    _burstTag        = -1;
    _pendingPeak     = kNaN;
    _pendingFreq     = kNaN;
    emit tagsChanged();
}
