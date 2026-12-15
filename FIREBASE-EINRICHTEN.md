# Firebase einrichten (für Konten, Freunde & Online-Duelle)

Ohne Firebase läuft Spotjagd im **Offline-Modus**: Der Spielstand bleibt auf dem Gerät, Duelle gehen nur gegen den Computer.
Firebase ist für so ein Projekt kostenlos (Spark-Tarif). Einrichtung: ca. 10 Minuten, am besten am Computer.

## 1. Projekt anlegen
1. https://console.firebase.google.com öffnen und mit einem Google-Konto anmelden.
2. **Projekt erstellen** → Name z. B. `spotjagd` → Google Analytics **aus** → erstellen.

## 2. Login einschalten
1. Links **Build → Authentication** → **Jetzt starten**.
2. Reiter **Anmeldemethode** → **E-Mail/Passwort** → aktivieren → speichern.
   (Spieler melden sich nur mit Spielername + Passwort an; eine echte E-Mail-Adresse wird nicht gebraucht.)
3. Reiter **Einstellungen** → **Autorisierte Domains** → **Domain hinzufügen** → `alnilam24.github.io`.

## 3. Datenbank anlegen
1. Links **Build → Firestore Database** → **Datenbank erstellen**.
2. Standort `europe-west3 (Frankfurt)` → **Produktionsmodus** → erstellen.
3. Reiter **Regeln** → alles löschen → den Inhalt der Datei `firestore.rules` aus diesem Repository einfügen → **Veröffentlichen**.

## 4. Web-App verbinden
1. Zur **Projektübersicht** (Zahnrad oben links → Projekteinstellungen) → unten bei „Meine Apps“ auf das Symbol **`</>`** (Web).
2. Name `spotjagd` → **App registrieren** (Hosting **nicht** ankreuzen).
3. Es erscheint ein Code mit `const firebaseConfig = { apiKey: ..., authDomain: ..., ... }`.
4. Diesen Block in `js/config.js` statt `null` eintragen – oder einfach an Claude schicken.

Die Werte in `firebaseConfig` sind nicht geheim; sie dürfen öffentlich im Repository stehen. Geschützt werden die Daten durch die Regeln aus Schritt 3.
