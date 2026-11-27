# Intel-Anbindung: Stand der Untersuchung und nächste Schritte

Stand: 27.11.2026. **Es wurde kein Request an Intel geschickt.** Alles Technische
stammt aus dem Quellcode von
[IITC-CE](https://github.com/IITC-CE/ingress-intel-total-conversion),
Commit `0fca326` vom 24.11.2026 (ISC-Lizenz).

## 1. Zuerst entscheiden: Nutzungsbedingungen

| Quelle | Aussage |
|---|---|
| [Niantic Spatial Terms](https://www.nianticspatial.com/en/terms), §7.1, geändert 20.02.2026 | Untersagt Zugriff und Download mit Tools wie Crawlern und Data-Mining-Werkzeugen, außer mit von Niantic Spatial dafür bereitgestellten. Auch das Umgehen technischer Maßnahmen ist untersagt. |
| [Ingress Agent Guidelines](https://support.ingress.com/hc/en-us/articles/41140677724827-Ingress-Agent-Guidelines), Abschnitt "Play fair" | "Using modified or unofficial software" ist verboten. |
| [IITC-CE FAQ](https://iitc.app/faq) | Niantic betrachte IITC und jede andere inoffizielle Software als Verstoß; Nutzung auf eigenes Risiko. |

`ingress.com/terms` leitet auf die Niantic-Spatial-Bedingungen weiter. Die
Bedingungen nennen Ingress nicht namentlich. Die Seiten wurden über ein
zusammenfassendes Abrufwerkzeug gelesen; vor einer Entscheidung bitte im
Original prüfen. Das ist keine Rechtsberatung.

**Folge:** Eine App, die Intel automatisiert abfragt, verstößt nach diesem
Befund voraussichtlich gegen die Bedingungen. Möglich sind Kontosperren und
Probleme bei der Store-Prüfung.

## 2. Login: ungelöstes Problem

- IITC Mobile erlaubt für den Login u. a. `signin.nianticspatial.com`,
  `accounts.google.*`, Facebook und `appleid.apple.com`
  (`mobile/.../LoginUrlChecker.java`).
- Es nutzt dafür eine eingebettete WebView und verändert den User-Agent
  (`IITC_Mobile.java`, `sanitizeUserAgent`, entfernt u. a. `; wv`).
- Google [blockiert OAuth in eingebetteten WebViews](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/)
  seit dem 30.09.2021. Den Block per User-Agent zu umgehen, sollte diese App
  nicht übernehmen.
- Custom Tabs und `ASWebAuthenticationSession` geben die Cookies von
  `intel.ingress.com` nicht an die App weiter. Ein Rücksprung in eine fremde App
  mit Token oder eine offizielle API für Dritte ist mir nicht bekannt.

Die Vorgabe "Login im Systembrowser **und** Session in der App" ist damit nach
heutigem Kenntnisstand nicht erfüllbar.

## 3. Score-Request laut IITC

```
POST https://intel.ingress.com/r/getRegionScoreDetails
Content-Type: application/json; charset=utf-8
X-CSRFToken: <Wert des Cookies "csrftoken">
Cookie: <Session-Cookies des angemeldeten Browsers>

{"latE6": <int>, "lngE6": <int>, "v": "<40 Hex-Zeichen>"}
```

- `v` liest IITC zur Laufzeit aus dem Skript der Intel-Seite
  (`extract_niantic_parameters.js`). Der Wert ändert sich mit Updates der Seite;
  dann antwortet der Server mit `{"error": "out of date"}`.
- Antwortet der Server nicht mit JSON, wertet IITC das als abgelaufene Session.

Von IITC gelesene Felder unter `result` (schematisch, keine echte Antwort):

| Feld | Verwendung in IITC |
|---|---|
| `regionName` | Name der Cell |
| `gameScore` | `[ENL, RES]`, als Durchschnittsstand behandelt |
| `scoreHistory` | Zeilen `[checkpoint, ENL, RES]`; Lücken sind möglich |
| `topAgents` | Namen anderer Spieler. Diese App soll sie **nicht** speichern. |

- Fehlt `result`, gilt der Abruf als fehlgeschlagen.
- Zahlen werden mit `parseInt` gelesen, können also als Strings kommen.
- Cycle-Start: `floor(jetzt / 175 h) * 175 h` (Unix-Epoche). Checkpoint *n*
  liegt *n* × 5 h danach.
- IITCs Hochrechnung füllt fehlende Checkpoints mit dem Median. Das ist eine
  Schätzung von IITC, keine belegte Server-Semantik.

## 4. Cell-Namen (für Meilenstein 4)

`plugins/regions.js`: Scoring-Cells sind S2-Zellen der Stufe 6. Der Name besteht
aus Würfelfläche (`AF AS NR PA AM ST`), einer Zahl 01–16, einem Codewort und
einer Nummer 00–15 aus der Hilbert-Kurve. Bei ungeraden Flächen sind I und J
vertauscht. Bei Übernahme des Algorithmus den ISC-Lizenzhinweis mitführen und
gegen bekannte Cell-Namen testen.

## 5. Nicht verifiziert

Echte Antwort, Name und Lebensdauer des Session-Cookies, Rate Limits, ob sich
`v` auch ohne Browser zuverlässig auslesen lässt, Verhalten rund um den
Cycle-Wechsel.

## 6. Nächste Schritte

1. **Weg wählen:**
   - **A – Erlaubnis anfragen** bei Niantic Spatial. Empfohlen vor Meilenstein 2.
   - **B – Manuelle Eingabe/Import** der Checkpoint-Werte. Kein automatisierter
     Zugriff; Datenbank, Diagramm und Widgets bleiben nutzbar.
   - **C – WebView-Login oder Cookie-Übernahme.** Verstößt voraussichtlich gegen
     die Bedingungen, WebView scheidet für Google-Konten nach Googles Regeln aus,
     und die Vorgabe zum sicheren Login wäre nicht erfüllt.
2. **Für A oder C – echte Antwort als Testfixture:** Im Desktop-Browser bei
   Intel anmelden, Entwicklertools → Netzwerk, Region Scores öffnen, nur den
   Antworttext von `getRegionScoreDetails` kopieren, `topAgents` entfernen.
   **Niemals Cookies, Tokens oder Request-Header weitergeben.**
3. Danach Parser gegen die Fixture schreiben und `IntelScoreService`
   implementieren.
4. Erst dann Session-Speicherung mit `flutter_secure_storage` ergänzen.
