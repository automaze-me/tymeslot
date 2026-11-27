# Azure-App für Outlook-Kalender aus mehreren M365-Tenants

Diese Anleitung beschreibt die einmalige Einrichtung der Microsoft-Entra-ID-App, mit der Tymeslot Outlook-Kalender und Microsoft-Teams-Meetings anbindet — auch für Nutzer aus fremden Microsoft-365-Tenants.

Das Gegenstück für Google ist [`GOOGLE_APP_SETUP.md`](GOOGLE_APP_SETUP.md).

## Das Grundprinzip vorweg

Du registrierst **genau eine** App in **deinem** Entra-ID-Tenant und markierst sie als *multitenant*. Kunden aus fremden M365-Tenants registrieren nichts — sie durchlaufen nur den OAuth-Consent. Beim ersten Consent legt Microsoft in deren Tenant automatisch einen Dienstprinzipal ("Enterprise Application") an, der auf deine Registrierung zeigt.

Tymeslot nutzt **delegierte Berechtigungen** (jeder Nutzer verbindet sein eigenes Postfach) gegen den `/common`-Endpoint. Das ist wichtig für die Konfiguration unten. Das Alternativmodell — *Application permissions* mit Admin-Consent pro Tenant und Zugriff auf alle Postfächer — unterstützt der Code nicht.

**Voraussetzung:** Ein Konto mit der Rolle *Anwendungsadministrator* oder *Globaler Administrator* im eigenen Tenant. Für die Kunden-Tenants sind keinerlei Rechte nötig.

## Schritt 1 — App registrieren

1. [portal.azure.com](https://portal.azure.com) → **Microsoft Entra ID** → **App registrations** → **New registration**
2. **Name:** z. B. `Tymeslot` (dieser Name steht später im Consent-Dialog beim Kunden — also ein Produktname, kein interner Codename)
3. **Supported account types:** ⚠️ Der entscheidende Punkt:

   > **Accounts in any organizational directory (Any Microsoft Entra ID tenant – Multitenant) and personal Microsoft accounts (e.g. Skype, Xbox)**

   Diese Option ist richtig, weil der Code gegen `https://login.microsoftonline.com/common/oauth2/v2.0` geht — und `/common` deckt Geschäfts- *und* Privatkonten ab. Sollen **nur** Firmen-Tenants zugelassen werden, nimm die Variante ohne "personal accounts"; `/common` funktioniert dann für Work-Accounts weiter, private Outlook.com-Konten laufen in `AADSTS50020`.

   Die Single-Tenant-Option ist hier falsch — Nutzer aus fremden Tenants bekommen sonst `AADSTS700016` ("Application not found in the directory").
4. **Redirect URI:** Plattform **Web**, Wert:

   ```
   https://DEINE-DOMAIN/auth/outlook/calendar/callback
   ```

5. **Register**
6. Auf der Overview-Seite die **Application (client) ID** kopieren → das wird `OUTLOOK_CLIENT_ID`.

## Schritt 2 — Alle Redirect-URIs eintragen

**Authentication** → **Web** → **Add URI**. Es müssen alle URIs drinstehen, die in den eigenen Umgebungen verwendet werden (Produktion, Staging, lokal):

```
https://DEINE-DOMAIN/auth/outlook/calendar/callback
https://DEINE-DOMAIN/auth/teams/video/callback
https://staging.DEINE-DOMAIN/auth/outlook/calendar/callback
https://staging.DEINE-DOMAIN/auth/teams/video/callback
http://localhost:4000/auth/outlook/calendar/callback
http://localhost:4000/auth/teams/video/callback
```

Hinweise:

- Die zweite URI (`/auth/teams/video/callback`) ist nötig, weil **eine** Microsoft-App bei Tymeslot sowohl Outlook-Kalender als auch Teams-Videomeetings abdeckt — beide lesen `OUTLOOK_CLIENT_ID`/`OUTLOOK_CLIENT_SECRET`.
- `http://` ist ausschließlich für `localhost` erlaubt, sonst immer HTTPS.
- Der Abgleich ist **exakt**: Trailing Slash, Groß-/Kleinschreibung und Port müssen stimmen, sonst `AADSTS50011`.
- **Implicit grant / hybrid flows:** nichts ankreuzen. Tymeslot nutzt den Authorization-Code-Flow.
- **Allow public client flows:** auf **Nein** lassen (die App ist ein vertraulicher Client mit Secret).

## Schritt 3 — API-Berechtigungen

**API permissions** → **Add a permission** → **Microsoft Graph** → **Delegated permissions**. Diese sechs hinzufügen:

| Berechtigung | Wofür |
| --- | --- |
| `Calendars.ReadWrite` | Termine lesen und anlegen (auch Teams-Meetings entstehen als Kalendereintrag) |
| `User.Read` | Profil/Mailadresse des verbindenden Nutzers |
| `offline_access` | Refresh-Token — ohne das bricht die Anbindung nach einer Stunde ab |
| `openid` | ID-Token |
| `profile` | Name im ID-Token |
| `email` | Mailadresse im ID-Token |

Optional, je nach Anwendungsfall:

- `Calendars.ReadWrite.Shared` — wenn Nutzer auch freigegebene bzw. Stellvertreter-Kalender einbinden sollen. Der Provider akzeptiert diesen Scope bereits (`lib/tymeslot/integrations/calendar/outlook/provider.ex`), angefordert wird er standardmäßig nicht.

**Nicht** hinzufügen: *Application permissions* jeglicher Art. Die verlangen zwingend Admin-Consent in jedem Kunden-Tenant und machen das Onboarding unnötig schwer — der Code benutzt sie nicht.

"Grant admin consent for …" auf dieser Seite betrifft nur den eigenen Tenant. Für Kunden-Tenants ist das wirkungslos (siehe Schritt 7).

## Schritt 4 — Client Secret erzeugen

**Certificates & secrets** → **Client secrets** → **New client secret**

- Beschreibung: z. B. `tymeslot-prod-2026`
- Gültigkeit: max. **24 Monate** (mehr lässt Microsoft nicht mehr zu)
- **Value** sofort kopieren → `OUTLOOK_CLIENT_SECRET`

> ⚠️ Zwei Klassiker: Der Wert ist **nur direkt nach dem Anlegen sichtbar** — danach nie wieder. Und gebraucht wird die Spalte **Value**, nicht **Secret ID**; die ID einzusetzen ergibt `AADSTS7000215 – Invalid client secret provided`.

Das Ablaufdatum gehört in den Kalender. Läuft das Secret ab, brechen **alle** Tenants gleichzeitig weg. Für den Wechsel lassen sich zwei Secrets parallel gültig halten und in Ruhe umstellen.

Für Produktion wäre ein **Zertifikat** statt eines Secrets sicherer — das unterstützt der aktuelle Tymeslot-Code aber nicht, er sendet `client_secret` beim Token-Tausch.

## Schritt 5 — Token-Konfiguration (falls die Mailadresse fehlt)

Tymeslot liest die E-Mail-Adresse aus dem ID-Token, um die Verbindung dem richtigen Konto zuzuordnen. Bei manchen Tenant-Konfigurationen fehlt der `email`-Claim. Dann:

**Token configuration** → **Add optional claim** → Token-Typ **ID** → `email` auswählen → beim Hinweis "Turn on the Microsoft Graph email permission" zustimmen.

## Schritt 6 — Branding und Publisher Verification

Das ist bei Multi-Tenant kein Kosmetik-Thema: Ohne verifizierten Herausgeber zeigt der Consent-Dialog im Kunden-Tenant eine gelbe **"Unverified"**-Warnung, und viele Admins blockieren unverifizierte Apps per Richtlinie grundsätzlich.

**Branding & properties**:

- Logo hochladen
- **Home page URL**, **Terms of service URL**, **Privacy statement URL** setzen (Pflicht für die Verifizierung)
- **Publisher domain** auf die verifizierte Domain setzen

**Publisher verification**: Dafür ist ein Microsoft-Partner-Konto (Partner One ID / früher MPN-ID) nötig, dessen Domain zum Tenant passt. Danach unter **Branding & properties** → **Publisher verification** → **Add MPN ID** eintragen. Ergebnis: ein blaues "Verified"-Badge im Consent-Dialog.

Das lässt sich nachziehen — für erste Tests ist es nicht nötig, für Vertrieb an Firmenkunden praktisch schon.

## Schritt 7 — Was im Kunden-Tenant passiert

Der Normalfall: Der Nutzer klickt in Tymeslot auf "Outlook verbinden", sieht den Consent-Dialog, stimmt zu, fertig. Voraussetzung ist, dass im Kunden-Tenant Nutzer-Consent erlaubt ist (Standard: erlaubt für Berechtigungen mit geringem Risiko — `Calendars.ReadWrite` fällt je nach Richtlinie nicht immer darunter).

**Wenn der Tenant Nutzer-Consent eingeschränkt hat**, bekommt der Nutzer "Need admin approval" (`AADSTS65001` bzw. eine Admin-Consent-Anforderung). Dann gibt es zwei Wege:

**a) Der Admin stimmt einmalig für den ganzen Tenant zu.** Dieser Link geht an ihn (Platzhalter ersetzen, alles in einer Zeile):

```
https://login.microsoftonline.com/{tenant-id-oder-domain}/adminconsent?client_id={DEINE_CLIENT_ID}&redirect_uri=https://DEINE-DOMAIN/auth/outlook/calendar/callback
```

Die `redirect_uri` muss eine der in Schritt 2 registrierten sein. Nach der Zustimmung können alle Nutzer des Tenants ohne weitere Nachfrage verbinden.

**b) Der Nutzer stellt eine Admin-Consent-Anfrage**, sofern der Tenant den Admin-Consent-Workflow aktiviert hat — dann läuft das ohne eigenes Zutun.

Was der Kunden-Admin danach in **seinem** Portal sieht und steuern kann (Entra ID → **Enterprise applications** → die App):

- **Permissions** — was er freigegeben hat, mit Möglichkeit zum Widerruf
- **Properties → Assignment required** — steht das auf *Yes*, können nur explizit zugewiesene Nutzer/Gruppen verbinden; alle anderen laufen in `AADSTS50105`
- **Conditional Access** — Richtlinien (MFA, konforme Geräte, IP-Bereiche) greifen auch für diese App; ein Refresh-Token kann dadurch vorzeitig ungültig werden

## Schritt 8 — Werte in Tymeslot eintragen

```bash
OUTLOOK_CLIENT_ID=<Application (client) ID aus Schritt 1>
OUTLOOK_CLIENT_SECRET=<Secret Value aus Schritt 4>
OUTLOOK_STATE_SECRET=<openssl rand -base64 32>

# Für Graph-Change-Notifications (Push statt Polling):
WEBHOOK_BASE_URL=https://DEINE-DOMAIN
```

`OUTLOOK_STATE_SECRET` kommt **nicht** von Microsoft, den erzeugst du selbst. Er ist der HMAC-SHA256-Schlüssel, mit dem Tymeslot den OAuth-`state` signiert, damit der Callback an den Nutzer gebunden bleibt, der den Flow gestartet hat (`lib/tymeslot/integrations/shared/oauth/state.ex`, `lib/tymeslot_web/helpers/oauth_state_guard.ex`). Eigenschaften:

- Ohne ihn crasht der Flow beim Klick auf "Verbinden", nicht schon beim Start der App.
- Ein Wert deckt Outlook-Kalender **und** Teams ab — beide lesen dieselbe Variable (`lib/tymeslot/integrations/shared/microsoft_config.ex`).
- Auf allen Instanzen identisch setzen — der Flow kann auf einer anderen Node zurückkommen, als er gestartet ist.
- Getrennt von `GOOGLE_STATE_SECRET` und `ZOOM_STATE_SECRET` halten.
- Rotation ist billig: betroffen sind nur laufende Autorisierungen (TTL 1 Stunde), keine gespeicherten Tokens.

`WEBHOOK_BASE_URL` wird für Echtzeit-Updates gebraucht: Tymeslot registriert dann Graph-Subscriptions auf `POST /webhooks/outlook-calendar` und `POST /webhooks/outlook-lifecycle`. Diese Endpunkte müssen öffentlich per HTTPS mit gültigem Zertifikat erreichbar sein (Microsoft ruft sie mit einem Validierungs-Handshake auf). Ohne die Variable läuft die Synchronisation über Polling weiter — in Azure ist dafür nichts zu konfigurieren.

## Test

1. Neuen Nutzer in Tymeslot anlegen, **Outlook-Kalender verbinden**
2. Mit einem Konto aus einem **fremden** Tenant anmelden — nicht dem eigenen. Nur so wird die Multi-Tenant-Konfiguration wirklich getestet; im Heimat-Tenant funktioniert auch eine falsch registrierte Single-Tenant-App.
3. Im Consent-Dialog prüfen: steht der richtige App-Name da, und ist die Liste der Berechtigungen die aus Schritt 3?
4. Nach dem Redirect: erscheinen die Kalender? Wird ein Testtermin in beide Richtungen synchronisiert?
5. Zweiten Tenant testen — idealerweise einen mit strengerer Consent-Richtlinie, damit der Admin-Consent-Weg einmal selbst durchlaufen wurde.

## Fehlercodes, die häufig auftreten

| Code | Ursache | Lösung |
| --- | --- | --- |
| `AADSTS700016` | App im Tenant nicht gefunden | Registrierung ist Single-Tenant → Schritt 1 korrigieren |
| `AADSTS50011` | Redirect-URI stimmt nicht überein | URI exakt (inkl. Schema, Port, Slash) in Schritt 2 nachtragen |
| `AADSTS7000215` | Ungültiges Client Secret | Secret **Value** statt Secret **ID** verwenden; oder Secret abgelaufen |
| `AADSTS65001` | Kein Consent erteilt | Admin-Consent-Link aus Schritt 7 |
| `AADSTS50020` | Kontotyp passt nicht | Privatkonto bei "nur organizational directory" → Account-Typ erweitern |
| `AADSTS50105` | Nutzer nicht zugewiesen | Kunden-Admin: *Assignment required* auf "No" oder Nutzer zuweisen |
| `AADSTS900023` | Tenant unbekannt | Tippfehler in der Tenant-ID im Admin-Consent-Link |

## Laufender Betrieb

- **Secret-Ablauf** ist der häufigste Totalausfall. Zwei Monate vorher ein zweites Secret anlegen, deployen, altes löschen.
- **Refresh-Tokens** laufen bei 90 Tagen Inaktivität ab; bei Passwortwechsel, Conditional-Access-Verstößen oder Consent-Widerruf sofort. Tymeslot muss den Nutzer dann zum Neuverbinden auffordern — das ist normal und kein Konfigurationsfehler.
- **Neue Scopes** später hinzuzufügen bedeutet: alle bestehenden Tenants müssen erneut zustimmen. Also jetzt einmal sauber überlegen, ob `Calendars.ReadWrite.Shared` mit rein soll.
- **App-Löschung**: Wird die Registrierung gelöscht, brechen alle Kunden-Tenants gleichzeitig weg — die Dienstprinzipale dort werden verwaist.
