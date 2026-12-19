// NDG Android Auto slot. This card reports the radio link independently of projection.
import QtQuick 2.3
Item {
    id: card
    property var pg: null
    property var hub: null
    property string phase: "unknown"
    property string detail: ""
    property var labels: ({
        absent: "No supported adapter found",
        detected: "USB adapter detected",
        bound: "USB driver bound",
        failed: "Radio check failed"
    })
    width: pg ? pg.cw : 400
    height: 194
    Timer {
        interval: 400; running: !!card.hub; repeat: true; triggeredOnStart: true
        onTriggered: card.hub.readTo("/tmp/.ndg_usb_wifi.json", function(raw) {
            var state = {}
            try { state = JSON.parse(raw) || {} } catch (e) {}
            card.detail = state.detail || ""
            card.phase = state.phase || "unknown"
        })
    }
    NdgCard {
        width: card.width; height: card.height; title: "USB Wi-Fi"; note: "Automatic selection"
        help: "The drive carries the software. The adapter supplies the radio. A Wi-Fi link alone does not establish Android Auto."
        Text { width: parent.width; elide: Text.ElideRight; font.family: "HKMC_FONT_B"; font.pixelSize: 24
            color: card.phase === "bound" ? "#5BD17A" : "#E8BD72"
            text: card.labels[card.phase] || "Waiting for status" }
        Text { y: 40; width: parent.width; color: "#C9CDD2"; font.pixelSize: 18; font.family: "HKMC_FONT_R"
            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: card.detail }
        Text { y: 98; color: "#A3A8AE"; font.pixelSize: 16; text: "See Android Auto above for phone connection status." }
    }
}
