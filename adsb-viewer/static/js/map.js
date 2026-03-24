const map = L.map('map').setView([47.0707, 15.4395], 10);

L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19,
    attribution: '© OpenStreetMap'
}).addTo(map);

if ("geolocation" in navigator) {
    navigator.geolocation.getCurrentPosition(function(position) {
        const userLat = position.coords.latitude;
        const userLon = position.coords.longitude;
        
        // Karte auf den User-Standort zentrieren
        map.setView([userLat, userLon], 12);
        
        // Optional: Marker für den eigenen Standort setzen, ENTFERNEN WENN NICHT BENÖTIGT
        L.marker([userLat, userLon], {
            icon: L.divIcon({
                html: '<div style="background-color: blue; width: 12px; height: 12px; border-radius: 50%; border: 2px solid white;"></div>',
                className: 'user-location-icon',
                iconSize: [12, 12]
            })
        }).addTo(map).bindPopup("Mein Standort");

        // Daten an Backend schicken
        fetch('/api/location', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ lat: userLat, lon: userLon })
        }).catch(err => console.error("Error sending location:", err));
        
        console.log(`Standort ermittelt: ${userLat}, ${userLon}`);
    }, function(error) {
        console.warn("Standortzugriff verweigert oder Fehler:", error.message);
    });
}

function getPlaneIcon(heading) {
    return L.divIcon({
        html: `<div style="transform: rotate(${heading || 0}deg); transform-origin: center; width: 24px; height: 24px;"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="black"><path d="M21 16v-2l-8-5V3.5c0-.83-.67-1.5-1.5-1.5S10 2.67 10 3.5V9l-8 5v2l8-2.5V19l-2 1.5V22l3.5-1 3.5 1v-1.5L13 19v-5.5l8 2.5z"/></svg></div>`,        
        className: 'custom-plane-icon',
        iconSize: [24, 24],
        iconAnchor: [12, 12]
    });
}

function updateDashboard(data) {
    const tbody = document.getElementById('aircraft-list');
    let row = document.getElementById(`row-${data.icao}`);

    const callsign = data.call || data.icao;
    const typecode = (data.typecode && data.typecode !== "N/A") ? data.typecode : '-';
    const alt = data.alt ? Math.round(data.alt * 0.3048) : '-';
    const speed = data.speed ? Math.round(data.speed * 1.852) : '-';

    const innerHTML = `
        <td>${callsign}</td>
        <td>${typecode}</td>
        <td>${alt}</td>
        <td>${speed}</td>
    `;

    if (row) {
        row.innerHTML = innerHTML;
    } else {
        row = document.createElement('tr');
        row.id = `row-${data.icao}`;
        row.innerHTML = innerHTML;
        tbody.appendChild(row);
    }
}

function removeDashboardRow(icao) {
    const row = document.getElementById(`row-${icao}`);
    if (row) {
        row.remove();
    }
}

const planes = {};
const socket = new WebSocket('ws://' + window.location.host + '/ws');

socket.onopen = function() {
    console.log("WebSocket connection established");
};

socket.onmessage = function(event) {
    const data = JSON.parse(event.data);

    console.log("Incoming Data:", data);

    if (data.action === "delete") {
        if (planes[data.icao]) {
            map.removeLayer(planes[data.icao]);
            delete planes[data.icao];
        }
        removeDashboardRow(data.icao);
        return;
    }

    const callsign = data.call || data.icao;

    const regText = (data.registration && data.registration !== "N/A") ? `<br>Reg: ${data.registration}` : '';
    const typeText = (data.typecode && data.typecode !== "N/A") ? `<br>Typ: ${data.typecode}` : '';
    const opText = (data.operator && data.operator !== "N/A") ? `<br>Airline: ${data.operator}` : '';

    const speedKmH = data.speed ? Math.round(data.speed * 1.852) : null;
    const speedText = speedKmH ? `<br>Speed: ${speedKmH} km/h` : '';

    const altMeter = data.alt ? Math.round(data.alt * 0.3048) : null;
    const altText = altMeter ? `<br>Alt: ${altMeter} m` : '';

    const popupText = `<strong>${callsign}</strong>${regText}${typeText}${opText}${speedText}${altText}`;
    
    if (planes[data.icao]) {
        planes[data.icao].setLatLng([data.lat, data.lon]);

        if (data.heading !== undefined && data.heading !== null) {
            planes[data.icao].setIcon(getPlaneIcon(data.heading));
        }

        planes[data.icao].setPopupContent(popupText);
    } else {
        const heading = data.heading || 0;
        const marker = L.marker([data.lat, data.lon], {icon: getPlaneIcon(heading)})
            .addTo(map)
            .bindPopup(popupText, { closeButton: false });

        marker.on('mouseover', function (e) {
            this.openPopup();
        });

        marker.on('mouseout', function (e) {
            this.closePopup();
        });

        planes[data.icao] = marker;
    }
    updateDashboard(data);
};
