# Google-Cloud-Projekt für Google Kalender aus mehreren Workspace-Domains

Diese Anleitung beschreibt die einmalige Einrichtung des Google-OAuth-Clients, mit dem Tymeslot Google Kalender, Google Meet und optional den Google-Login anbindet — auch für Nutzer aus fremden Google-Workspace-Domains und für private Gmail-Konten.

Das Gegenstück für Microsoft 365 ist [`AZURE_APP_SETUP.md`](AZURE_APP_SETUP.md).

## Das Grundprinzip vorweg

Google kennt keine Tenant-Registrierung wie Microsoft. Ein OAuth-Client aus **einem** Google-Cloud-Projekt funktioniert grundsätzlich für **jedes** Google-Konto — die eigentliche Hürde ist nicht der Kunden-Tenant, sondern **Google selbst**: Solange der Zustimmungsbildschirm nicht veröffentlicht und verifiziert ist, ist die App auf 100 Testnutzer begrenzt und Refresh-Tokens verfallen nach 7 Tagen.

Merksatz für den Vergleich: Bei Microsoft verhandelst du mit dem Kunden-Admin, bei Google mit Google.

**Ein Client, drei Flows.** `GOOGLE_CLIENT_ID` und `GOOGLE_CLIENT_SECRET` bedienen in Tymeslot drei getrennte OAuth-Flows mit jeweils eigener Callback-Route:

| Flow | Callback | Scopes |
| --- | --- | --- |
| Google Kalender | `/auth/google/calendar/callback` | `openid`, `email`, `https://www.googleapis.com/auth/calendar` |
| Google Meet (Video) | `/auth/google/video/callback` | `openid`, `email`, `https://www.googleapis.com/auth/meetings.space.created` |
| Google-Login (SSO, optional) | `/auth/google/callback` | `email`, `profile` |

Der Login-Flow ist nur aktiv, wenn `ENABLE_GOOGLE_AUTH=true` gesetzt ist. Seine Redirect-URI muss trotzdem registriert werden, sobald du ihn nutzt.

## Schritt 1 — Projekt anlegen und APIs aktivieren

1. [console.cloud.google.com](https://console.cloud.google.com) → Projekt anlegen (z. B. `tymeslot-prod`)
2. **APIs & Services** → **Enable APIs and services**:
   - **Google Calendar API** — Pflicht
   - **Google Meet REST API** — nur wenn Google Meet als Videoanbieter genutzt wird (Tymeslot legt Meetings über `meet.googleapis.com/v2/spaces` an)

Der Google-Login braucht keine eigene API-Aktivierung.

Halte Produktion und Entwicklung in **getrennten Projekten**. Die Verifizierung (Schritt 4) hängt am Projekt, und ein Testprojekt willst du nicht durch den Review schicken.

## Schritt 2 — Zustimmungsbildschirm konfigurieren

**APIs & Services** → **OAuth consent screen** (in der neueren Console: **Google Auth Platform** → *Branding* / *Audience* / *Data Access*).

**User type: External.** *Internal* wirkt nur innerhalb der eigenen Workspace-Organisation und ist damit genau das Falsche für ein Produkt mit fremden Domains. Nutzer von außerhalb bekommen bei *Internal* die Fehlermeldung `org_internal`.

Pflichtangaben:

- **App name** — steht im Zustimmungsdialog, also der Produktname
- **User support email**
- **App logo** (Pflicht für die Verifizierung)
- **Application home page**, **Privacy policy URL**, **Terms of service URL** — jeweils auf einer Domain, die du in Schritt 5 verifizierst
- **Authorized domains** — deine Domain, ohne Subdomain und ohne Schema (`example.com`)
- **Developer contact information**

## Schritt 3 — Scopes eintragen

Unter **Data Access** → **Add or remove scopes**:

| Scope | Einstufung | Wofür |
| --- | --- | --- |
| `openid` | nicht sensibel | Kontoidentifikation |
| `email` | nicht sensibel | Zuordnung der Verbindung zum richtigen Konto |
| `.../auth/calendar` | **sensitive** | Kalender lesen und schreiben |
| `.../auth/meetings.space.created` | **sensitive** | Meet-Räume anlegen (nur mit Meet-Video) |
| `profile` | nicht sensibel | nur für den Google-Login |

Die Kalender-Scopes sind **sensitive**, nicht *restricted* — das ist der wichtige Unterschied: Du brauchst eine Google-Verifizierung (Schritt 4), aber **kein** CASA-Sicherheitsaudit durch einen externen Prüfer. Das bleibt Apps mit Gmail- oder Drive-Vollzugriff vorbehalten.

Tymeslot fordert den breiten `/auth/calendar`-Scope an (`lib/tymeslot/integrations/shared/oauth/google_oauth_helper.ex`), nicht das engere `calendar.events`. Wenn du im Review gefragt wirst, warum: Tymeslot liest die Kalenderliste, legt Termine an und schreibt Farben zurück.

## Schritt 4 — Veröffentlichen und verifizieren lassen

Der Publishing-Status steht unter **Audience**. Er entscheidet über Funktion oder Nichtfunktion im Alltag:

| Status | Folgen |
| --- | --- |
| **Testing** | Max. 100 explizit eingetragene Testnutzer. ⚠️ **Refresh-Tokens verfallen nach 7 Tagen** — jede Kalenderanbindung stirbt wöchentlich mit `invalid_grant`. |
| **In production**, unverifiziert | Alle Google-Konten können zustimmen, aber sehen den Warnbildschirm "Google hasn't verified this app" und müssen sich über *Advanced* durchklicken. Viele Workspace-Domains blockieren das. |
| **In production**, verifiziert | Sauberer Zustimmungsdialog mit App-Name und Logo, keine Begrenzung. |

Der 7-Tage-Ablauf im Testing-Modus ist der mit Abstand häufigste "die Integration geht ständig kaputt"-Grund. Für alles über einen Prototyp hinaus führt kein Weg an **In production** vorbei.

Für den Verifizierungsantrag (**Verification center**) brauchst du:

- verifizierte Inhaberschaft aller *Authorized domains* (Schritt 5)
- eine erreichbare Datenschutzerklärung auf dieser Domain, die die Nutzung der Google-Daten konkret beschreibt
- ein **YouTube-Demovideo**: der komplette OAuth-Flow inklusive sichtbarer Consent-Seite und anschließender Nutzung der Daten in der App
- eine Begründung pro angefordertem Scope

Rechne mit mehreren Tagen bis einigen Wochen und mit Rückfragen. Beantrage früh — das ist kein Schritt für den Tag vor dem Launch.

## Schritt 5 — Domain verifizieren

Zwei verschiedene Dinge, beide nötig:

1. **Search Console** ([search.google.com/search-console](https://search.google.com/search-console)) — Inhaberschaft der Domain nachweisen, mit demselben Konto, dem das Cloud-Projekt gehört. Voraussetzung für den Zustimmungsbildschirm und die Verifizierung.
2. **APIs & Services** → **Domain verification** — dieselbe Domain im Projekt eintragen. Das ist die Voraussetzung für **Push-Benachrichtigungen**: Google Calendar verweigert `events/watch`, wenn die Empfängerdomain dem Projekt nicht als verifiziert bekannt ist.

Ohne Schritt 2 funktioniert die Anbindung trotzdem — nur eben ohne Echtzeit-Updates, weil Tymeslot auf Polling zurückfällt.

## Schritt 6 — OAuth-Client erstellen

**APIs & Services** → **Credentials** → **Create credentials** → **OAuth client ID** → Typ **Web application**.

Unter **Authorized redirect URIs** alle Callbacks aller Umgebungen eintragen:

```
https://DEINE-DOMAIN/auth/google/calendar/callback
https://DEINE-DOMAIN/auth/google/video/callback
https://DEINE-DOMAIN/auth/google/callback
https://staging.DEINE-DOMAIN/auth/google/calendar/callback
https://staging.DEINE-DOMAIN/auth/google/video/callback
https://staging.DEINE-DOMAIN/auth/google/callback
http://localhost:4000/auth/google/calendar/callback
http://localhost:4000/auth/google/video/callback
http://localhost:4000/auth/google/callback
```

Hinweise:

- Die dritte Zeile je Umgebung (`/auth/google/callback`) ist der **Google-Login**. Weglassen, wenn `ENABLE_GOOGLE_AUTH` aus bleibt.
- **Keine Wildcards.** Google gleicht exakt ab — Schema, Host, Port, Pfad, Trailing Slash. Abweichung ⇒ `redirect_uri_mismatch`.
- `http://localhost` mit beliebigem Port ist erlaubt, sonst immer HTTPS.
- **Authorized JavaScript origins** bleiben leer; Tymeslot macht den Code-Flow serverseitig.

Nach dem Anlegen **Client ID** und **Client secret** übernehmen. Die aktuelle Console zeigt das Secret nur einmal an und bietet den JSON-Download — danach bleibt nur, ein neues zu erzeugen.

## Schritt 7 — Was in der Kunden-Domain passiert

Für private Gmail-Konten und für Workspace-Domains ohne Sonderregeln reicht die Zustimmung des Nutzers — kein Admin muss etwas tun.

**Workspace-Domains mit App-Zugriffssteuerung** sind der Google-Gegenwert zum Microsoft-Admin-Consent. Unter *Admin console → Security → Access and data control → API controls → App access control* kann ein Admin einstellen, dass nicht vertrauenswürdige Apps blockiert werden. Dann scheitert der Flow mit `admin_policy_enforced`, und der Nutzer sieht "Access blocked: … has not completed the Google verification process" oder einen Hinweis auf die Organisationsrichtlinie.

Was der Admin dafür braucht: deine **OAuth Client ID**. Er trägt sie unter *Configure new app → OAuth App Name Or Client ID* ein und setzt sie auf **Trusted**. Halte die Client ID also für den Support bereit — sie ist nicht geheim.

Zusätzlich kann ein Workspace-Admin per Sitzungsrichtlinie (*Google Cloud session control*) erzwingen, dass sich Nutzer regelmäßig neu anmelden. Dann laufen Refresh-Tokens früher ab als sonst, und Nutzer müssen die Verbindung gelegentlich erneuern. Das ist kein Fehler deiner Konfiguration.

## Schritt 8 — Werte in Tymeslot eintragen

```bash
GOOGLE_CLIENT_ID=<Client ID aus Schritt 6>
GOOGLE_CLIENT_SECRET=<Client secret aus Schritt 6>
GOOGLE_STATE_SECRET=<openssl rand -base64 32>

# Optional: Google-Login zusätzlich zu den Integrationen
ENABLE_GOOGLE_AUTH=true

# Für Push-Benachrichtigungen (Echtzeit statt Polling):
WEBHOOK_BASE_URL=https://DEINE-DOMAIN
```

`GOOGLE_STATE_SECRET` kommt **nicht** von Google, den erzeugst du selbst. Er ist der HMAC-SHA256-Schlüssel, mit dem Tymeslot den OAuth-`state` signiert, damit der Callback an den Nutzer gebunden bleibt, der den Flow gestartet hat (`lib/tymeslot/integrations/shared/oauth/state.ex`, `lib/tymeslot_web/helpers/oauth_state_guard.ex`). Eigenschaften:

- Ohne ihn crasht der Flow beim Klick auf "Verbinden", nicht schon beim Start der App.
- Auf allen Instanzen identisch setzen — der Flow kann auf einer anderen Node zurückkommen, als er gestartet ist.
- Getrennt von `OUTLOOK_STATE_SECRET` und `ZOOM_STATE_SECRET` halten.
- Rotation ist billig: betroffen sind nur laufende Autorisierungen (TTL 1 Stunde), keine gespeicherten Tokens.

`WEBHOOK_BASE_URL` aktiviert die Push-Kanäle auf `POST /webhooks/google-calendar`. Die Kanäle laufen nach etwa einer Woche ab; `RenewWebhookChannelsWorker` erneuert sie automatisch. Voraussetzung ist die Domain-Verifizierung aus Schritt 5 und ein öffentlich per HTTPS erreichbarer Endpunkt mit gültigem Zertifikat.

## Test

1. Neuen Nutzer in Tymeslot anlegen, **Google Kalender verbinden**
2. Mit einem Konto aus einer **fremden** Workspace-Domain anmelden, nicht mit dem Projektinhaber-Konto. Nur so siehst du, was Kunden sehen.
3. Im Zustimmungsdialog prüfen: richtiger App-Name, richtiges Logo, keine "unverified"-Warnung, und die Scope-Liste aus Schritt 3.
4. Nach dem Redirect: erscheinen die Kalender? Wird ein Testtermin in beide Richtungen synchronisiert?
5. **Nach mehr als 7 Tagen erneut prüfen**, ob die Verbindung noch lebt. Bricht sie mit `invalid_grant` ab, steht der Zustimmungsbildschirm noch auf *Testing*.
6. Mit privatem Gmail-Konto gegentesten — andere Richtlinien als bei Workspace.

## Fehlercodes, die häufig auftreten

| Fehler | Ursache | Lösung |
| --- | --- | --- |
| `redirect_uri_mismatch` | URI nicht exakt registriert | Schritt 6, auf Port und Trailing Slash achten |
| `invalid_grant` beim Refresh | Token abgelaufen oder widerrufen | Häufigster Grund: Consent-Screen steht auf *Testing* (7 Tage) |
| `admin_policy_enforced` | Workspace-Admin blockiert nicht vertrauenswürdige Apps | Client ID an den Admin, Freigabe als *Trusted* (Schritt 7) |
| `access_denied` | Nutzer hat abgebrochen, oder Domain-Richtlinie greift | Prüfen, ob eine Admin-Richtlinie dahintersteckt |
| `org_internal` | Consent-Screen steht auf *Internal* | Auf *External* umstellen (Schritt 2) |
| `invalid_client` | Client ID/Secret falsch oder aus anderem Projekt | Werte gegen die Credentials-Seite prüfen |
| "Google hasn't verified this app" | Produktion ohne Verifizierung | Verifizierung beantragen (Schritt 4) |
| `403` bei `events/watch` | Empfängerdomain nicht verifiziert | Domain verification im Projekt nachholen (Schritt 5) |

## Laufender Betrieb

- **Refresh-Tokens** verfallen nach 6 Monaten ohne Nutzung, bei Widerruf durch den Nutzer und bei Richtlinienänderungen der Workspace-Domain. Pro Konto und Client hält Google maximal 100 Refresh-Tokens; danach wird jeweils das älteste ungültig. Tymeslot fordert bei Neuverbindungen `access_type=offline` mit `prompt=consent` an, damit überhaupt ein Refresh-Token ausgestellt wird.
- **Neue Scopes** ziehen eine erneute Verifizierung nach sich und erfordern, dass alle bestehenden Nutzer neu zustimmen. Scope-Erweiterungen also bündeln.
- **Client Secret rotieren**: In der Console ein zweites Secret erzeugen, ausrollen, altes löschen. Anders als bei Microsoft laufen Google-Secrets nicht von allein ab.
- **Kontingente** stehen unter *APIs & Services → Quotas*. Sie gelten pro Projekt, nicht pro Kunde — mit wachsender Nutzerzahl im Blick behalten und rechtzeitig Erhöhung beantragen.
- **Projekt nicht löschen oder den Consent-Screen zurück auf *Testing* stellen** — beides trennt schlagartig alle angebundenen Konten.
