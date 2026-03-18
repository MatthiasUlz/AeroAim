const map = L.map('map').setView([47.0707, 15.4395], 10);

L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19,
    attribution: '© OpenStreetMap'
}).addTo(map);

function getPlaneIcon(heading) {
    return L.divIcon({
        html: `<svg style="transform: rotate(${heading}deg); transform-origin: center;" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="black"><path d="M21 16v-2l-8-5V3.5c0-.83-.67-1.5-1.5-1.5S10 2.67 10 3.5V9l-8 5v2l8-2.5V19l-2 1.5V22l3.5-1 3.5 1v-1.5L13 19v-5.5l8 2.5z"/></svg>`,
        className: 'custom-plane-icon',
        iconSize: [24, 24],
        iconAnchor: [12, 12]
    });
}

function calcHeading(lat1, lon1, lat2, lon2) {
    const dLon = (lon2 - lon1) * Math.PI / 180;
    const l1 = lat1 * Math.PI / 180;
    const l2 = lat2 * Math.PI / 180;
    const y = Math.sin(dLon) * Math.cos(l2);
    const x = Math.cos(l1) * Math.sin(l2) - Math.sin(l1) * Math.cos(l2) * Math.cos(dLon);
    return (Math.atan2(y, x) * 180 / Math.PI + 360) % 360;
}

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
        const oldPos = planes[data.icao].getLatLng();
        
        // Nur rotieren, wenn sich die Position tatsächlich geändert hat
        if (oldPos.lat !== data.lat || oldPos.lng !== data.lon) {
            const heading = calcHeading(oldPos.lat, oldPos.lng, data.lat, data.lon);
            planes[data.icao].setIcon(getPlaneIcon(heading));
        }
        planes[data.icao].setLatLng([data.lat, data.lon]);
    } else {
        planes[data.icao] = L.marker([data.lat, data.lon], {icon: getPlaneIcon(0)})
            .addTo(map)
            .bindPopup("Callsign: " + (data.call || data.icao));
    }
};