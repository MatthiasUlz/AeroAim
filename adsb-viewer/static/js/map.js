const map = L.map('map').setView([47.0707, 15.4395], 10);

L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19,
    attribution: '© OpenStreetMap'
}).addTo(map);

const planes = {};
const socket = new WebSocket('ws://' + window.location.host + '/ws');

socket.onopen = function() {
    console.log("WebSocket connection established");
};

socket.onmessage = function(event) {
    const data = JSON.parse(event.data);

    if (data.action === "delete") {
        if (planes[data.icao]) {
            map.removeLayer(planes[data.icao]);
            delete planes[data.icao];
        }
        return;
    }

    if (planes[data.icao]) {
        planes[data.icao].setLatLng([data.lat, data.lon]);
    } else {
        planes[data.icao] = L.marker([data.lat, data.lon])
            .addTo(map)
            .bindPopup("Callsign: " + (data.call || data.icao));
    }
};