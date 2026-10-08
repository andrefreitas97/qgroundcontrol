add_library(VideoManager
    GLVideoItemStub.cc
    GLVideoItemStub.h
    SubtitleWriter.cc
    SubtitleWriter.h
    VideoManager.cc
    VideoManager.h
    StreamSharingManager.cc
    StreamSharingManager.h
)

target_link_libraries(VideoManager
    PUBLIC
        qgc
        Qt5::Multimedia
        Qt5::OpenGL
        Qt5::Network
        Qt5::WebSockets
        VideoReceiver
)

target_include_directories(VideoManager INTERFACE ${CMAKE_CURRENT_SOURCE_DIR})
if (TARGET Qt5::GuiPrivate)
    target_link_libraries(VideoManager PRIVATE Qt5::GuiPrivate)
endif()
