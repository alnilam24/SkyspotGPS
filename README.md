# Spotjagd 📸🃏

Fahrzeuge jagen, Karten sammeln, Quartett battlen.

- **Jagd:** Fahrzeug mit der Handykamera fotografieren. Die Erkennung läuft direkt auf dem Gerät (TensorFlow.js / COCO-SSD) und erkennt Auto, Motorrad, LKW oder Bus. Danach Marke und Modell auswählen.
- **Karten & XP:** Jedes Modell ist eine Karte. Je seltener das Fahrzeug, desto mehr XP. Neue Karten geben doppelte XP. Jedes weitere Foto hebt die Karte ein Level höher (max. 10); höhere Level haben bessere Werte.
- **Duell:** Deck aus bis zu 10 Karten. Jede Runde wird eine zufällige Kategorie gezogen (PS, km/h, 0–100, Drehmoment, Hubraum, Gewicht, Seltenheit); beide wählen eine Karte, der bessere Wert gewinnt.
- **Freunde:** Konten, Freundesliste und Online-Duelle über Firebase – siehe [FIREBASE-EINRICHTEN.md](FIREBASE-EINRICHTEN.md).

Spielen: https://alnilam24.github.io/SkyspotGPS/ — in Safari über „Teilen → Zum Home-Bildschirm“ als App speichern.

## Fahrzeugdaten
`data/vehicles.json` enthält über 3.100 Automodelle (≈ 95 Marken, inkl. Oldtimer) sowie Motorräder, LKW und Busse.
Die Autodaten (Leistung, Drehmoment, Hubraum, Höchstgeschwindigkeit, 0–100, Gewicht, Baujahre) stammen aus dem Datensatz
[ilyasozkurt/automobile-models-and-specs](https://github.com/ilyasozkurt/automobile-models-and-specs) (Stand 10/2024, ursprünglich von autoevolution.com),
ergänzt um einige neuere Modelle. Pro Modell wird eine typische Motorisierung der neuesten Generation verwendet.
Die Seltenheit ist geschätzt (Marke, Leistung, Alter) – es gibt keine echten Zulassungszahlen.
