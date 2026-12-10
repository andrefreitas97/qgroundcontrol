/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include <QtCore/QAbstractListModel>
#include <QtCore/QElapsedTimer>
#include <QtCore/QMap>
#include <QtCore/QObject>
#include <QtCore/QTimer>
#include <QtCore/QVariantList>
#include <QtCore/QVector>
#include <QtPositioning/QGeoCoordinate>

#include <functional>

/// Eel tag detections from the Bravo SDR payload (loop antenna + SDR + Raspberry Pi).
///
/// The Pi sends NAMED_VALUE_FLOAT messages:
///   RF_NOISE  noise level, sent continuously
///   RF_TAG    tag ID, sent each time a tag ping is heard (0 = no tag detected, ignored)
///   RF_PEAK   peak level of that ping
///   RF_FREQ   frequency of that ping
/// RF_TAG, RF_PEAK and RF_FREQ of one ping arrive as separate messages, in any order,
/// so values that arrive within kBurstMs of each other are treated as one detection.
///
/// available turns true once any RF_ value arrives. The EEL TAGS panel itself is shown when
/// "Eel Tag SDR" is selected as the Bravo rear payload (AppSettings payloadEelSdr).
///
/// Each tag remembers where the drone was when its strongest ping (best RF_PEAK) was heard,
/// so it can be marked on the map (showOnMap). Until a peak arrives, the position of the
/// latest detection is used. Only pings heard with a good position count for the map: the
/// position provider returns an invalid coordinate when the GPS is not good enough (see
/// Vehicle::_commonInit), and such pings are listed but never move the tag's marker.
/// locatedPeak is the best peak heard with a good position (the one the marker is at);
/// bestPeak may be higher if a stronger ping came without one.
class EelTagTracker;

/// The tags as a list model for the EEL TAGS panel and the map, most recently heard first.
/// Rows are inserted, moved to the top and updated one at a time (never rebuilt), so a list
/// the user has scrolled keeps its place when tags are heard.
class EelTagModel : public QAbstractListModel
{
    Q_OBJECT
public:
    enum Roles {
        TagRole = Qt::UserRole + 1,
        HitsRole,
        FirstMsRole,
        LastMsRole,
        LastPeakRole,
        BestPeakRole,
        LocatedPeakRole,
        FreqRole,
        CoordinateRole,
        HasCoordinateRole,
    };

    explicit EelTagModel(const EelTagTracker* tracker, QObject* parent = nullptr);

    int                     rowCount    (const QModelIndex& parent = QModelIndex()) const override;
    QVariant                data        (const QModelIndex& index, int role) const override;
    QHash<int, QByteArray>  roleNames   () const override;

private:
    friend class EelTagTracker;
    const EelTagTracker* _tracker;
};

class EelTagTracker : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool         available       READ available      NOTIFY availableChanged)
    Q_PROPERTY(bool         receiving       READ receiving      NOTIFY receivingChanged)    ///< an RF_ value arrived in the last kNoDataMs
    Q_PROPERTY(double       noise           READ noise          NOTIFY noiseChanged)        ///< NaN until received
    // QObject* so QML needs no extra type registration; it is the EelTagModel (most recently heard first)
    Q_PROPERTY(QObject*     tagModel        READ tagModelObject CONSTANT)
    Q_PROPERTY(QVariantList tags            READ tags           NOTIFY tagsChanged)         ///< same as a list (rebuilt on every change)
    Q_PROPERTY(int          tagCount        READ tagCount       NOTIFY tagsChanged)
    Q_PROPERTY(int          lastTag         READ lastTag        NOTIFY tagsChanged)         ///< -1 before the first detection
    Q_PROPERTY(qint64       lastDetectionMs READ lastDetectionMs NOTIFY tagsChanged)        ///< ms since epoch, 0 before the first
    Q_PROPERTY(bool         showOnMap       READ showOnMap      WRITE setShowOnMap NOTIFY showOnMapChanged)   ///< tag markers on the fly view map

public:
    explicit EelTagTracker(QObject* parent = nullptr);

    /// rawName is the NAMED_VALUE_* name field: char[10], not null terminated when all 10 are used
    void handleNamedValue(const char* rawName, double value);

    Q_INVOKABLE void clear();

    /// Where the drone is now; used to place the tags on the map
    void setPositionProvider(std::function<QGeoCoordinate()> provider) { _positionProvider = provider; }

    bool            available       () const { return _available; }
    bool            receiving       () const { return _receiving; }
    double          noise           () const { return _noise; }
    QVariantList    tags            () const;
    QAbstractItemModel* tagModel    () { return _model; }
    QObject*        tagModelObject  () { return _model; }
    int             tagCount        () const { return _tags.count(); }
    int             lastTag         () const { return _lastTag; }
    qint64          lastDetectionMs () const { return _lastDetectionMs; }
    bool            showOnMap       () const { return _showOnMap; }
    void            setShowOnMap    (bool show);

    static constexpr qint64 kBurstMs = 1000;
    /// The SDR sends its noise level continuously: nothing for this long means it stopped (receiving false)
    static constexpr int    kNoDataMs = 5000;

    // Position good enough to place a tag on the map (used by Vehicle's position provider)
    static constexpr int    kMinFixType = 3;        ///< GPS_FIX_TYPE_3D_FIX or better
    static constexpr double kMaxHAccM   = 5.0;      ///< horizontal accuracy, when the GPS reports it
    static constexpr double kMaxHdop    = 2.0;      ///< otherwise HDOP

signals:
    void availableChanged   ();
    void receivingChanged   ();
    void noiseChanged       ();
    void tagsChanged        ();
    void tagDetected        (int tag);
    void showOnMapChanged   ();

protected:
    /// Time source, overridable by tests
    virtual qint64 _nowMs() const;
    QGeoCoordinate _position() const;

private:
    friend class EelTagModel;

    struct Tag {
        int     id          = 0;
        int     hits        = 0;
        qint64  firstMs     = 0;
        qint64  lastMs      = 0;
        double  lastPeak;
        double  bestPeak;
        double  locatedPeak;                ///< best peak heard with a good position
        double  freq;
        QGeoCoordinate  coordinate;         ///< drone position at the best peak (or latest detection)
    };

    void _setAvailable  ();
    void _handleTag     (double value, qint64 now);
    void _handlePeak    (double value, qint64 now);
    void _handleFreq    (double value, qint64 now);
    void _applyPeak     (Tag& tag, double peak, const QGeoCoordinate& here);
    void _rowChanged    (int id);

    bool                _available          = false;
    bool                _receiving          = false;
    QTimer              _noDataTimer;                ///< restarted by every RF_ value
    bool                _showOnMap          = false;
    std::function<QGeoCoordinate()> _positionProvider;
    double              _noise;
    QMap<int, Tag>      _tags;
    QVector<int>        _order;                     ///< tag IDs, most recently heard first (model rows)
    EelTagModel*        _model;
    int                 _lastTag            = -1;
    qint64              _lastDetectionMs    = 0;

    // Current ping: values of the same ping may arrive before or after RF_TAG
    double              _pendingPeak;
    double              _pendingFreq;
    qint64              _pendingPeakMs      = 0;
    qint64              _pendingFreqMs      = 0;
    int                 _burstTag           = -1;
    qint64              _burstMs            = 0;
    bool                _burstHasPeak       = false;
    bool                _burstHasFreq       = false;
};
