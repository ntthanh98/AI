import QtQuick
import QtWebEngine

WebEngineView {
    id: view
    property string videoId: ""
    profile: WebEngineProfile { offTheRecord: true }
    settings.playbackRequiresUserGesture: false
    backgroundColor: "#10121e"

    onVideoIdChanged: {
        if (!/^[A-Za-z0-9_-]{11}$/.test(videoId))
            return
        loadHtml('<!doctype html><html><head><meta name="referrer" content="no-referrer-when-downgrade">'
            + '<style>html,body,iframe{margin:0;width:100%;height:100%;border:0;background:black}</style>'
            + '</head><body><iframe title="YouTube" allow="autoplay; encrypted-media; fullscreen" src="'
            + 'https://www.youtube.com/embed/' + videoId
            + '?autoplay=1&amp;playsinline=1"></iframe></body></html>',
            "https://github.com/ntthanh98/AI")
    }
}
