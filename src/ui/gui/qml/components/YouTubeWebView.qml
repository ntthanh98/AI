import QtQuick
import QtWebEngine

WebEngineView {
    id: view
    property url pageUrl: "about:blank"
    url: pageUrl
    profile: WebEngineProfile { offTheRecord: true }
    backgroundColor: "#10121e"

    onNavigationRequested: function(request) {
        if (!request.isMainFrame)
            return
        const target = request.url.toString()
        if (target !== "about:blank" &&
            !/^https:\/\/(?:[a-z0-9-]+\.)?youtube\.com(?:\/|$)/i.test(target))
            request.action = WebEngineNavigationRequest.IgnoreRequest
    }
}
