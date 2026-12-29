# DAI – Delphi AI

DAI ist ein Design-Time-Package für Delphi 13 / RAD Studio 13 (`BDS 37.0`). Es stellt lokal laufenden KI-Clients einen MCP-Server zur Verfügung und
vermittelt kontrollierte Zugriffe auf die Delphi OpenToolsAPI.

Die DAI-Oberfläche folgt der tatsächlich geladenen IDE-Sprache: Deutsch, Englisch, Französisch oder Japanisch.
Dies umfasst Einstellungen, Statusmenü und Hinweise, Indexverwaltung und Fehlerberichtüberschriften, Berechtigungsdialoge,
Projektbestätigungen sowie die Anleitung zur manuellen Clientregistrierung. Die Spracherkennung verwendet die offizielle RTL-Ressourcenauflösung
für die laufende bds.exe und berücksichtigt damit auch die über BDSSetLang eingestellte IDE-Sprache. Die Bibliotheks-/Compilersprache wird nicht
herangezogen. Ohne passende IDE-Sprachressource gilt Englisch; ohne ausdrückliche IDE-Sprachvorgabe verwendet die RTL ihre reguläre Sprachauswahl.
Datums- und Zahlenformate folgen weiterhin den regionalen Einstellungen. Technische Kennungen, Pfade, Konfigurationsbeispiele und
übergebene Texte bleiben unverändert; rohe Backend-/Betriebssystemdiagnosen werden in ihrer Originalsprache angezeigt.

Zum Betrieb benötigt DAI sein zur IDE-Version und -Architektur passendes Package (bei Delphi 13: `DAI370.bpl`) und die mit Delphi installierten Runtime-/Design-Time-Packages.
Eigene PAS/DCU/DCP-Dateien oder GetIt-Packages werden nicht benötigt. Port, Token, Berechtigungsdateien und die Clientregistrierung bleiben Konfiguration.
Die eigenständige `DAI.McpBridge.exe` gehört neben die BPL. Sie startet bei Bedarf den Broker für die aktuelle Windows-Anmeldung.
Delphi meldet sich per Named Pipe an. KI-Clients erreichen den Broker über STDIO oder den optionalen lokalen HTTP-Endpunkt.
Der Broker beantwortet die Werkzeugabfrage auch bei geschlossener IDE. Der separate STDIO-Eintrag `dai_start` kann Delphi ausdrücklich starten,
laufende IDEs prüfen und eine IDE auch ohne aktives DAI schließen.

Die bestehende Fehlersuche-Toolbar (`sDebugToolBar`) erhält einen DAI-Schalter mit Serverzustand und Port im Tooltip. Ein Klick startet/stoppt den Server;
das Dropdown öffnet die DAI-Optionen/Berechtigungen oder setzt Sitzungsfreigaben zurück. DAI erstellt dafür keine eigene Toolbar.
Solange ein IDE-Menü geöffnet ist, werden Status- und Layoutaktualisierungen der DAI-Werkzeugleiste zurückgestellt.
Das DAI-Dropdown verwendet feste Tastenkürzel, damit der Statustimer keinen Neuaufbau des angezeigten Menüs auslöst.
Transparente Serversymbole zeigen eine graue Pause für inaktiv, ein grünes Play-Dreieck für aktiv und ein rotes X bei Fehlern.
Bei aktivem Server zeigt ein gelber Kreis MCP-Zugriff innerhalb der letzten 15 Sekunden, danach ein ockerfarbener Kreis bis 15 Minuten.
Ohne Zugriff oder nach mehr als 15 Minuten zeigt ein violettes Fragezeichen fehlende KI-Registrierung; ein orangefarbenes Warnsymbol empfiehlt eine Aktualisierung oder Prüfung.
Bei aktueller Registrierung erscheint wieder Play. Inaktiv zeigt immer Pause, auch bei Fehlern, Registrierungswarnungen und verfügbaren Updates.
Bei aktivem Server haben Fehler Vorrang vor Registrierungshinweisen. Alle Diagnosen bleiben unabhängig vom Symbol im Tooltip erhalten.
Die Registrierungsprüfung läuft nach dem Package-Start, beim Aktivieren/Deaktivieren und nach Registrieren, Deregistrieren, Bereinigen oder Speichern der Einstellungen.
Sie berücksichtigt den gewählten Verbindungsbereich und alle unterstützten KI-Clients. Fehlende weitere Clients stören eine vorhandene aktuelle Registrierung nicht.
Während der beiden Zugriffszustände bleibt das Zugriffssymbol erhalten; der Tooltip enthält weiterhin den Registrierungshinweis. Die Prüfung schreibt keine Clientdateien.
Die Zugriffsanzeige zählt Werkzeugaufrufe, die der Broker an diese IDE weitergeleitet hat, auch wenn ein Werkzeug einen Fehler meldet.
Abfragen am Broker verändern die Anzeige der IDE nicht. Der bestehende Statustimer aktualisiert sie alle 500 ms.
Ein blauer Aufwärtspfeil ist als eigener Zustand „Neue DAI-Version verfügbar“ vorbereitet. Eine spätere Updateprüfung kann ihn über
`TDAIIDEToolbar.SetUpdateAvailable(True, 'Versionsnummer')` setzen und mit `False` wieder löschen; standardmäßig ist er ausgeschaltet.
Es gibt dafür noch keine automatische Updateprüfung oder Netzwerkabfrage. Fehler, Zugriffszustände und Registrierungsprobleme behalten Vorrang;
eine bekannte neue Version steht auch dann im Tooltip.
Die primäre Größe beträgt 16×16; weitere Auflösungen werden der IDE über `INTAServices280.AddImage` angeboten. Dafür wird Delphis Standardpackage `vclimg` verwendet.
Die DAI-Aktion hat denselben stabilen Besitzer wie die IDE-ActionList. Beim Entfernen werden auch Toolbar-Klone derselben Aktion beseitigt.
Der DAI-Button trägt zusätzlich die persistente Standardproperty `Tag = $44414931` (DAI1). Diese Kennung übersteht das Leeren des
Komponentennamens beim Toolbarrestore und ermöglicht die Wiederverwendung des eigenen Buttons auch ohne Aktion oder Menü.
DAI verbindet diese Referenzen erneut und entfernt nur eindeutig eigene markierte Duplikate; fremde Kennungen bleiben erhalten.
Bereits vorhandene namenlose Altreste ohne Marker erhalten dadurch nachträglich keinen Eigentumsnachweis.
Ein öffentlicher ToolsAPI-Lesenotifier erfasst den ursprünglich benannten DAI-Button beim Toolbarrestore. Nach dem Lesen wird dieses
eigene Objekt wieder mit Aktion und Menü verbunden; auch ein Restore vor dem ersten UI-Aufbau erzeugt damit keinen zusätzlichen Button.
Nur unmittelbar nach dieser bestätigten Wiederverwendung darf außerdem ein einzelner vollständig inerter historischer Altrest entfernt werden.
Eine begrenzte Migration entfernt die bestätigten alten drei bis fünf vollständig inerten Dropdown-Buttons unmittelbar zwischen „Rückkehr“
und dem eigenen DAI-Button. Der Rückkehr-Button wird über die konkrete Aktion der offiziellen IDE-ActionList erkannt, da Delphi die
Komponentennamen beim Wiederherstellen verlieren kann. Die Prüfung berücksichtigt auch spätere Desktoprestores bei erhaltenen Controls;
abweichende Controls, fremde Aktionen und Objekte im Abbau bleiben erhalten.
Nach Einbinden und Bereinigen ergänzt DAI den fehlenden horizontalen Platz bis zum rechten Rand seines tatsächlichen nativen Buttonrechtecks.
Die feste Breite der IDE-Toolbar kann sonst einen vorhandenen VCL-sichtbaren Button vollständig abschneiden. Position, Höhe, DPI,
Größenbeschränkungen und bereits größere Breiten werden berücksichtigt; gewöhnliche Refreshes verändern die Breite nicht.
Die ReadOnly-Fensterinspektion liefert dafür Button-/Clientrechtecke, native Sichtbarkeit und Bildbestand. `visible` allein bezeichnet
die VCL-Eigenschaft; der native Clientbereich entscheidet, ob der Button tatsächlich Platz hat.
Die Optionsseite zeigt über „Skill und MCP-Werkzeuge“ den aktuellen dynamischen Katalog; Details zur Clientregistrierung sind um vier Leerzeichen eingerückt.

`ide_window_control(action)` bietet `minimize`, `restore`, `foreground`, `background` und `close`. Windows kann eine Vordergrundanforderung ablehnen;
die Antwort meldet den tatsächlichen Fensterzustand. `close` bestätigt vor `WM_CLOSE` den normalen Schließauftrag, keine abgeschlossene Beendigung.
Delphi behält seine Speicherrückfragen und kann das Schließen abbrechen. Das Werkzeug benötigt Rechte zum Ändern der IDE-/DAI-Einstellungen, `close` zusätzlich Ausführungsrechte.

Die Debugger-ToolsAPI liefert die Windows-Prozess-ID, Threads, Debuggerzustand und Speicherzugriff. Fenster und Dialoge des Debuggees werden mit
`debugger_windows_list` über diese PID und die WinAPI gelesen; direkte fremde VCL-Formobjekte werden nicht angeboten. `Screen.ActiveCustomForm` gehört
zum VCL-Prozess der IDE. Beim angehaltenen Debuggee können dessen Controltexte wegen blockierter Nachrichtenverarbeitung fehlen.

## Projekt-Erweiterungen

`project_tools_list` entdeckt zusätzliche Werkzeuge für das ausgewählte geladene Projekt. `project_tool_call` ruft sie über
`extension`, `tool` und `arguments` auf. Ohne `project` gilt das aktive Projekt; unbekannte oder inzwischen geschlossene Projekte
werden abgewiesen. Beide Zugriffe benötigen Projektleserechte, bevor DAI einen Provider anspricht. Der Aufruf eines
schreibenden Werkzeugs benötigt zusätzlich Projektschreibrechte („Projekt und Projektdateien ändern“).

Projektabhängige Logik bleibt außerhalb des DAI-Packages. Ein optionales IDE-Package stellt eine direkt von `Application` besessene
Komponente mit der Schnittstelle aus `SDK/DAI.ProjectTools.Provider.inc` bereit. Die Deklaration wird in einer eigenen Unit eingebunden;
Host und Erweiterung dürfen keine gleichnamige SDK-Unit in getrennten BPLs enthalten. Eine feste Package-Abhängigkeit zu DAI ist nicht nötig.

DAI entdeckt die Komponenten bei jedem Aufruf im IDE-Hauptthread. Providerreferenzen werden dort vor der Rückkehr freigegeben;
daher funktionieren beide Ladefolgen und das Entfernen des Provider-Packages ohne gespeicherte Callback-Adressen.
Metadaten und Aufrufe dürfen keine UI-Nachrichten pumpen. Metadaten dürfen weder einen Backendzugriff starten noch Zustände verändern.
Version 1 bleibt ausschließlich lesend. Schreibfähige Provider implementieren `IDAIMCPProjectExtensionV2`. Ihre Werkzeuge
deklarieren `annotations.readOnlyHint` ausdrücklich als Boolean. `destructiveHint` ist optional und gilt standardmäßig als
`false` für Lese- und `true` für Schreibwerkzeuge. Nach einer Schreibfreigabe prüft DAI das geladene Projekt und die
Werkzeugdeklaration erneut, bevor es den Provider aufruft. Provider sind vertrauenswürdiger installierter Code.
Die statischen MCP-Werkzeuge benötigen bei Providerwechseln keine dynamische Tool-Listenbenachrichtigung.

Beispielablauf: `project_tools_list({})`, anschließend
`project_tool_call({"extension":"project-extension","tool":"search","arguments":{"query":"Suchtext"}})` mit den tatsächlich
zurückgegebenen Kennungen und dem angegebenen Eingabeschema. Die Beschreibungen und projektspezifischen Hinweise der Erweiterung beachten.

## Unabhängiger Delphi-Starthelfer

Die lokale Clientregistrierung ergänzt `dai_start` neben `dai`. Der Helfer startet beim Verbinden des MCP-Clients, seine Werkzeuge funktionieren
auch ohne laufendes Delphi. Registriert wird der vollständige EXE-Pfad der gerade registrierenden IDE; die letzte Registrierung je Client legt
Version und Win32-/Win64-IDE für diesen Registrierungsnamen fest. Ein ausdrücklich verwendetes `-r`-Profil wird gezielt übernommen; andere IDE-Startargumente werden nicht wiederholt.

In den DAI-Optionen ist **„KI darf die Delphi-IDE starten und beenden“** standardmäßig aktiviert. Diese Freigabe gilt gemeinsam für alle
Delphi-Versionen und Profile desselben Windows-Benutzers. Nach dem Speichern sperrt eine deaktivierte Option `delphi_start`, beide Modi von
`delphi_stop` und `ide_window_control` mit `action: close`. Andere Fensteraktionen bleiben verfügbar. Die bestehenden DAI-Berechtigungen gelten zusätzlich.
`dai_start` bleibt registriert; `delphi_status` und `ide_status` liefern unter `lifecycle_control` die aktuelle Freigabe und den Grund.
Bereits laufende Helfer lesen die gespeicherte Freigabe erneut; dafür ist weder eine erneute Registrierung noch ein Clientneustart erforderlich.
Der gemeinsame Wert `AllowIDEStartStop` liegt unter `HKEY_CURRENT_USER\Software\DelphiAI\DAI` in der 64-Bit-Registryansicht.
Fehlender Schlüssel/Wert bedeutet erlaubt; ein ungültiger oder unlesbarer Wert sperrt Start und Beenden. Ein unveränderter Optionsdialog oder
das Speichern anderer DAI-Einstellungen überschreibt die Freigabe nicht. Abbrechen verwirft ungespeicherte Checkboxänderungen.
Codex, Claude Code/Desktop, Gemini CLI/Code Assist, Hermes, LM Studio und OpenClaw erhalten den zusätzlichen lokalen STDIO-Eintrag.
Für Eigent wird eine manuelle Konfiguration beschrieben; für Gemini Desktop gibt es weiterhin keinen verifizierten lokalen MCP-Registrierungsweg.
OpenClaw benötigt einen lokalen Windows-Gateway, Hermes ein natives Windows-Profil. Der Helfer stellt keinen zusätzlichen HTTP-Listener bereit.

| Werkzeug | Funktion |
|---|---|
| `delphi_status` | Helferversion, registrierter DAI-Stand, registrierte IDE und laufende IDEs mit PID, EXE, Architektur, Version und Prozessstartzeit; DAI-Erreichbarkeit und tatsächlich antwortende Version. |
| `delphi_start` | Registrierte IDE starten oder eine eindeutig passende laufende Instanz wiederverwenden; begrenzt auf DAI-Bereitschaft warten. |
| `delphi_stop` | Externes normales Schließen mit `mode: close`; ausdrücklich erzwungenes Beenden mit `mode: terminate`; auf das Prozessende warten. |

Zuerst `dai/ide_window_control` mit `action: close` verwenden. Danach mit `dai_start` das Prozessende prüfen. Bei nicht erreichbarem DAI oder einer
blockierten IDE hilft `delphi_stop`. `close` sendet `WM_CLOSE` an das verifizierte IDE-Hauptfenster und bewahrt Speicherrückfragen sowie Abbruch.
`terminate` beendet ausschließlich den ausgewählten Prozess hart; ungespeicherte Änderungen gehen verloren. Es gibt keine automatische Eskalation
bei Timeout, Speicherrückfrage oder Abbruch. Erst `outcome: exited` beziehungsweise `not_running` bestätigt, dass die Zielinstanz beendet ist.
Ein verschwundener HTTP-Port genügt dafür nicht.

Die Standardauswahl verwendet die eindeutig laufende registrierte EXE. Bei mehreren passenden Instanzen oder besonderen IDE-Profilen zum Beenden
`process_id` und die unveränderte `creation_time` aus `delphi_status` angeben. Die Prozessstartzeit ist eine dezimale FILETIME-Zeichenfolge.
Der Helfer hält während Aktion und Wartephase einen geprüften Prozesshandle, damit eine erneut vergebene PID keine andere Instanz trifft.
Bei einem besonderen Profil wird eine schon laufende Instanz nur wiederverwendet, wenn sie von diesem Helfer mit diesem Profil gestartet wurde.
Der Helfer beendet keine IDE beim Schließen seiner STDIO-Eingabe und verwirft oder speichert beim normalen Schließen keine Änderungen selbst.

`ide_running` bedeutet, dass mindestens eine IDE-Instanz gefunden wurde; `registered_ide_running` bezeichnet die registrierte EXE.
`running_ides` enthält die Instanzen der aktuellen Windows-Sitzung. Nicht zugängliche Prozesse werden als unverifiziert gemeldet;
`enumeration_complete: false` kennzeichnet einen unvollständig feststellbaren Zustand. Eine weitere IDE wird dann nicht blind gestartet.
Der DAI-Status gilt für den registrierten Endpunkt: `active`, `unreachable`, `unauthorized` oder `unverified`. Der Token wird ausschließlich an einen
verifizierten Delphi-Listener gesendet. Andere laufende IDEs und ein nicht erreichbarer Endpunkt beweisen nicht, dass DAI insgesamt inaktiv ist.
Die tatsächliche DAI-Version stammt aus der MCP-Antwort, die registrierte Version bleibt separat. Nach dem Start kann ein zuvor fehlgeschlagener
HTTP-Eintrag ein erneutes Verbinden des KI-Clients benötigen. Bereits laufendes Delphi mit deaktiviertem DAI wird nicht automatisch neu gestartet.

`timeout_ms` ist optional: Start standardmäßig 20000, Stop 5000, jeweils maximal 30000 Millisekunden. Nach einer Wartezeit kann die IDE weiterhin
laufen; Status erneut prüfen. Auch ohne Token funktionieren die lokalen Prozesswerkzeuge, die DAI-Bereitschaft kann dann nicht bestätigt werden.
Manueller Aufruf (der Client kommuniziert anschließend über STDIN/STDOUT):

```text
DAI.McpBridge.exe --launcher --url http://127.0.0.1:7331/mcp --ide "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\bds.exe" --dai-version 1.2.45
```

Alle automatisch registrierten Starthelfer und die Angaben für die manuelle Registrierung enthalten mit `--dai-version` die DAI-Version der registrierenden IDE.
Der reguläre STDIO-Aufruf verwendet `--stdio`. Die Broker-Version steht in der MCP-Initialisierung, die Version einer angeschlossenen IDE in `dai_instances_list`.

## Gemeinsame Verbindungsdaten

Port und Bearer-Token werden standardmäßig für alle Delphi-Versionen und IDE-Profile desselben Windows-Benutzers gemeinsam verwendet.
Die Option **„Verbindungseinstellungen für alle Delphi-Versionen und Profile gemeinsam verwenden“** steht direkt über den Verbindungsfeldern.
Wird sie deaktiviert, verwendet dieses IDE-Profil wieder eigene Verbindungsdaten. Der HTTP-Schalter folgt demselben Verbindungsbereich wie Port und Token.
IDE-Autostart, Logging und Referenzpfade bleiben IDE-spezifisch. Der Starthelfer startet weiterhin die bei der letzten Clientregistrierung hinterlegte `bds.exe`.

Der gemeinsame Bereich liegt unter `HKEY_CURRENT_USER\Software\DelphiAI\DAI\Connection` in der 64-Bit-Registryansicht.
Beim ersten Laden wird dort ein vorhandenes gültiges lokales Port-/Token-Paar übernommen; ohne Altwerte werden Standardport und ein neuer Token verwendet.
Bereits vorhandene gemeinsame Daten haben Vorrang. Die Auswahl des Bereichs und die bisherigen lokalen Daten bleiben im jeweiligen BDS-/Profilzweig.
Beim Umschalten zeigt der Dialog gespeicherte Werte des Zielbereichs und behält bearbeitete Entwürfe je Bereich bis zum Schließen des Dialogs.
Die Auswahl wird erst mit Speichern oder Registrieren dauerhaft übernommen; Abbrechen speichert sie nicht. Manuelles Serverstarten bleibt vorläufig.

Andere bereits geöffnete IDEs lesen die aktuellen gemeinsamen Daten beim Öffnen ihrer DAI-Optionen und vor dem Start eines inaktiven Servers erneut.
Ein aktiver Server behält seine laufende Konfiguration bis zum bewussten Übernehmen bzw. Neustarten. Unverändertes Speichern in einer zweiten IDE
überschreibt keine inzwischen geänderten gemeinsamen Verbindungsdaten. Ändern sich Port oder Token, müssen die betroffenen Clients erneut registriert
werden; beim Wechsel der laufenden IDE muss der Client gegebenenfalls seine MCP-Verbindung neu herstellen.

Die Clientregistrierung verwendet den gewählten Einstellungsbereich auch für die Servernamen:

| Verbindungsdaten | MCP-Server | Starthelfer |
|---|---|---|
| Gemeinsam | `dai` | `dai_start` |
| Lokal, Delphi 11 / BDS 22.0 | `dai_bds22_0` | `dai_bds22_0_start` |
| Lokal, Delphi 12 / BDS 23.0 | `dai_bds23_0` | `dai_bds23_0_start` |
| Lokal, Delphi 13 / BDS 37.0 | `dai_bds37_0` | `dai_bds37_0_start` |

Bei einem eigenen IDE-Registryprofil ergänzt DAI `_p` und eine stabile Kennung aus dem Profilpfad vor `_start`.
Die Namen hängen von der BDS-/IDE-Version ab. Win32- und Win64-IDEs desselben Registryprofils verwenden denselben Einstellungsbereich;
die letzte Registrierung dieses Bereichs legt die Startarchitektur fest. Die DAI-Optionen und `ide_status` zeigen die tatsächlichen Namen.
Gemeinsame und mehrere lokale Registrierungen können nebeneinander in derselben Clientkonfiguration stehen. Updates und Deregistrierung betreffen
ausschließlich den gerade gewählten Bereich. Ein Bereichswechsel entfernt keine vorherige Registrierung; zum Entfernen diesen Bereich wählen und deregistrieren.
Codex erhält eigene Verwaltungsblöcke pro Bereich, andere Clients eigene Verwaltungsdateien. Bestehende globale Verwaltungsdateien bleiben kompatibel.
Eine alte Registrierung `dai` wird beim ersten lokalen Registrieren erhalten, weil ihre Zugangsdaten auch zu einer anderen IDE gehören können.
Für die neuen Namen den gewünschten lokalen Bereich einmal registrieren und die betroffene MCP-Verbindung neu laden. Der gemeinsame Skill bleibt
für alle Bereiche derselbe und wird erst mit der letzten Codex-Registrierung entfernt. Die nachfolgend beschriebene Sperre auf einen aktiven DAI-Server gilt weiterhin.

Der Knopf **„Registrierungen suchen und entfernen“** in den DAI-Optionen durchsucht die bekannten Konfigurationsdateien des ausgewählten KI-Clients
beziehungsweise aller Clients. Der Dialog zeigt auch Registrierungen anderer Delphi-Versionen und Profile sowie alte Codex-Einträge unter APPDATA.
So lässt sich eine vergessene Registrierung entfernen, nachdem die zugehörige Delphi-Version deinstalliert wurde. Die alte IDE und ihre Bridge müssen
dazu nicht vorhanden sein. Client, Server-/Starthelfername, Bereich und Dateipfad helfen bei der Auswahl; Port-/Token-Inhalte werden nicht angezeigt.
Erst **„Ausgewählte entfernen“** entfernt genau das gewählte Paar beziehungsweise seinen Codex-Verwaltungsblock und legt eine Sicherung an.
Die Suche verändert keine Konfiguration. Optionsentwürfe bleiben erhalten; Verbindungsbereich, Port und Token werden nicht für die Bereinigung umgestellt.
DAI prüft den Treffer vor dem Schreiben erneut und entfernt ausschließlich unveränderte verwaltete Einträge. Nach zwischenzeitlichen Änderungen erneut suchen.
Manuell veränderte, nicht verwaltete oder beschädigte Treffer bleiben gesperrt; fremde MCP-Server und andere DAI-Bereiche bleiben erhalten.
Betroffene KI-Clients müssen ihre MCP-Verbindung nach dem Entfernen neu laden.

## Gemeinsame Portverwaltung

Optional kann DAI unter `Tools → Options → Third Party → DAI` Ports mit anderen Windows-Benutzern und Anwendungen abstimmen.
„Portverwaltung einrichten“ legt `%ProgramData%\h5uPortReservation` und die Beschreibung `.DAI` bei Bedarf an. Eine laufende
Verwaltungssoftware ist nicht nötig; nur Anwendungen, die das gemeinsame Format unterstützen, berücksichtigen die Reservierungen.
Auf normalen Desktop-PCs erscheint kein Einrichtungsdialog. Bei einem belegten Port weist die Fehlermeldung auf die gemeinsame Verwaltung hin.
Auf Windows Server fragt DAI beim Speichern oder Registrieren, wenn für den aktuellen Verbindungsbereich noch kein Port reserviert ist.
Bei „Ja“ werden Verwaltung und exakte Portreservierung sofort eingerichtet; die Reservierung bleibt auch bei späterem Abbruch bestehen.
Bei „Nein“ wird in diesem Optionsdialog nicht erneut gefragt; „Abbrechen“ unterbricht Speichern oder Registrierung.
Eine Remoteverbindung zu einem Desktop allein gilt nicht als Windows Server.

Der eingerichtete DAI-Portbereich wird angezeigt; ein bereits gewählter Port außerhalb dieses Bereichs bleibt zulässig und unverändert.
„Freien Port suchen“ schlägt einen Port im gemeinsamen Bereich vor. Ohne DAI-Bereich beginnt die Suche beim eingetragenen Port;
bereits vorhandene gemeinsame Reservierungen werden trotzdem berücksichtigt. Ein kurzer Windows-TCP-Bindetest prüft zusätzlich, ob
auch andere Programme den Port belegen. Die Suche ändert nur das Eingabefeld und reserviert oder speichert nichts.

„Port reservieren“ reserviert ausschließlich den angezeigten Port dauerhaft, auch wenn der Optionsdialog abgebrochen wird. Bei einem
Konflikt wird kein anderer Port still ausgewählt. Den Port anschließend speichern oder die Clients registrieren; bei Portänderungen
müssen deren Verbindungen gegebenenfalls neu geladen werden. Mehrere Reservierungen desselben Bereichs sind möglich; „Port freigeben“
entfernt nach Bestätigung nur den angezeigten Port. Damit bleiben alte Clientregistrierungen bei einer Umstellung geschützt.

Für einen bereits reservierten Verbindungsbereich wird auch ein manuell geänderter Port vor dem Speichern reserviert. Ein Konflikt
verhindert das Speichern. Ein anderer freier Port kann auch vorläufig aus dem Optionsdialog gestartet werden, ohne ihn zu reservieren;
bei vorhandener gemeinsamer Verwaltung werden fremde Reservierungen geprüft. Gemeinsame und IDE-/Profilverbindungen erhalten eigene Kennungen.
Suchergebnis und Reservierung sind keine dauerhafte Windows-Socketbindung: Der Serverstart prüft die Verfügbarkeit erneut. Portdateien
enthalten keine Tokens.
[Dateiformat, Rechte und Zusammenarbeit mit anderen Anwendungen](PORT_RESERVATION.md).

## Benennung

- Package und Projekt: `DAI`
- Anzeigename: `Delphi AI`
- Alle Pascal-Units und Unit-Dateien beginnen mit dem kleingeschriebenen Namespace-Präfix `h5u.`
- Unterfunktionen sind in Dateinamen und Unit-Namen mit Punkten getrennt, zum Beispiel `h5u.DAI.Permissions.Manager.pas`
- Pascal-Quellzeilen sind auf höchstens 180 Zeichen begrenzt
- Im Quelltext dieses DAI-Repositories zwei Leerzeichen zur Einrückung verwenden; beim Bearbeiten von Projekten die Delphi-Einrückungsoptionen beachten
- Zugriffe auf die RTL-Sperrklasse werden immer als `System.TMonitor` qualifiziert, damit keine Kollision mit `Vcl.Forms.TMonitor` entsteht

## MCP-Server

Der HTTP-Endpunkt des Brokers ist standardmäßig ausgeschaltet. Für HTTP-Clients in den DAI-Optionen **HTTP-Endpunkt aktivieren** wählen.
Der aktivierte Endpunkt lauscht ausschließlich auf `127.0.0.1`, mit dem voreingestellten Port unter:

```text
http://127.0.0.1:7331/mcp
```

Der Zugriff ist mit einem Bearer-Token geschützt. Autostart, Port, Token, Logging, zusätzliche Referenzverzeichnisse und Berechtigungen werden unter
`Tools → Options → Third Party → DAI` verwaltet. Der Options-Frame zeigt neben dem frei änderbaren Port den Standardwert `7331`.

DAI registriert `Bearer` über Indys `OnParseAuthentication`. Dadurch erreicht der Authorization-Header den MCP-Handler, der den Token prüft und bei einem falschen Wert kontrolliert HTTP 401 zurückgibt.

`unauthorized`/HTTP 401 entsteht vor der Werkzeug- und Berechtigungsprüfung. Deshalb öffnet sich dabei auch bei **Nachfragen** kein Freigabedialog.
Zuerst URL und Token des Clients mit dem laufenden Server abgleichen. Bereits gestartete Bridge-/Starthelferprozesse behalten ihre beim Start
übernommenen Verbindungsdaten; nach einer Änderung müssen auch diese Clientverbindungen neu gestartet werden. Die Datei kann bereits korrekt
registriert sein, während eine ältere Verbindung noch den vorherigen Token verwendet.

Server-, Client-, Codex- und Skillstatus in den DAI-Optionen sind umrahmte, schreibgeschützte Textfelder mit Umbruch und Scrollen.
Mit **Strg+A**, **Strg+C** lassen sich vollständige Fehlermeldungen und Pfade kopieren. Die Clientliste zeigt die konkrete Registrierungsursache.
Ein Konflikt um einen nicht sicher zugeordneten Eintrag kann auch das Deregistrieren blockieren; die Meldung bezieht sich dann weiterhin auf
vorhandene Konfiguration und verschwindet erst nach bewusster Bereinigung des betreffenden Eintrags.

Ein Bearer-Token muss keine GUID sein. DAI erzeugt standardmäßig eine kleingeschriebene GUID ohne geschweifte Klammern, weil dieses Format kompakt,
zufällig sowie problemlos in HTTP-Headern und der verwalteten Codex-TOML-Konfiguration verwendbar ist. Über `Token erzeugen` kann ein neuer Wert erstellt
werden. Bei vorhandenen HTTP-Registrierungen ist danach `Registrieren` aufzurufen, damit der neue Token in den HTTP-Clientkonfigurationen übernommen wird.

Ein belegter HTTP-Port lässt die IDE-Anbindung über Named Pipe bestehen. Unter Windows teilen sich RDP-Sitzungen den TCP-Portbereich.
Für gleichzeitige HTTP-Nutzung je Anmeldung einen eigenen Port konfigurieren. STDIO funktioniert unabhängig von einem TCP-Port.
Ein explizit mit `--http` eingerichteter Port kann weiterhin verfügbar sein, wenn Delphi einen anderen Port verwendet.

DAI unterstützt den klassischen MCP-Initialisierungsablauf und die moderne `server/discover`-Methode. Bei Codex-Anfragen wird `_meta.threadId` ausgewertet.
Dadurch können Session-Freigaben nach Projekt und Codex-Chat getrennt werden. Fehlt die Chat-ID, verwendet DAI ersatzweise die MCP-Transport-Session.
Fehlen beide Identitäten, wird „Für diese Session“ aus Sicherheitsgründen wie eine einmalige Freigabe behandelt.

Klassische Transport-Sitzungen laufen nach 30 Minuten ohne Anfrage ab. Laufende Anfragen zählen als aktiv; das Zeitlimit beginnt erneut nach ihrer Antwort.
DAI entfernt abgelaufene Sitzungen beim nächsten Sessionzugriff oder Initialisieren gezielt. Bei 1.024 aktiven Sitzungen erhalten neue Initialisierungen
HTTP 503 mit `Retry-After: 60`; bestehende Sitzungen bleiben gültig. Authentifiziertes `DELETE /mcp` mit `Mcp-Session-Id` beendet eine klassische Sitzung
mit HTTP 204. Abgelaufene oder beendete IDs erhalten HTTP 404; der Client muss neu initialisieren. Moderne Anfragen bleiben ohne Transport-Sitzung.
Die STDIO-Brücke verwendet pro Prozess eine eigene Sitzungskennung.

## Broker und Delphi-Instanzen

~~~text
DAI.McpBridge.exe --stdio
DAI.McpBridge.exe --http --bind 127.0.0.1 --port 7332
~~~

`DAI.McpBridge.exe --help` zeigt die Optionen und die Version. Mit `--version` wird nur die Versionsnummer ausgegeben.

`--stdio` beantwortet MCP-Anfragen über stdin und stdout. `--http` richtet am Hintergrundprozess einen lokalen Endpunkt ein und kehrt zurück.
Der explizite Aufruf `--http` richtet unabhängig vom Optionsschalter einen HTTP-Endpunkt ein.
Bind-Adresse und Port sind optional. Ohne expliziten Port verwendet `--http` den gemeinsam gespeicherten DAI-Port oder den Standard `7331`.
Der Bearer-Token kommt aus `DAI_MCP_TOKEN` oder aus den gemeinsamen DAI-Verbindungseinstellungen des Windows-Benutzers.
Für einen Windows-Start bei der Anmeldung kann derselbe `--http`-Aufruf als Autostart-Verknüpfung hinterlegt werden.

Der Broker bleibt beim Beenden von Delphi verfügbar. Mehrere Instanzen derselben Windows-Anmeldung können sich gleichzeitig anmelden.
Named Pipe und der HTTP-Broker prüfen die Windows-Anmeldesitzung des Clientprozesses. Der Broker speichert den letzten bestätigten Werkzeugkatalog pro
BDS-Exe-Pfad und Registry-Profil im Benutzerprofil. `tools/list` nutzt den Katalog einer eindeutig bestimmten IDE, ihren zuletzt gespeicherten Katalog oder den mitgelieferten DAI-Katalog.

- `dai_instances_list` zeigt die verbundenen IDEs mit `instance_id`, BDS-Pfad, Registry-Profil, Architektur und PID.
- `dai_target_tools` liest den Katalog einer ausgewählten IDE. Mit `bds_path` und `registry_key` funktioniert die Abfrage auch offline.
- `dai_ide_start` startet eine bereits bestätigte Installation und ihr Profil über beide Transporte. Die Start-/Beendigungserlaubnis muss aktiv sein.
- Ein verbundenes Ziel reicht für Aufrufe ohne Auswahl. Bei mehreren passenden IDEs gibt der Broker einen Auswahlfehler zurück.
- Das optionale Werkzeugargument `ide` wählt das Ziel. `bds_path` und `registry_key` adressieren dieselbe Installation und dasselbe Profil nach
  einem Neustart. `architecture` und `pid` helfen bei der Auswahl unter mehreren passenden Instanzen.
  `instance_id` bindet einen Folgeaufruf an genau die bisherige Instanz, etwa beim Debuggen.
- STDIO kann mit `--ide <BDS-Exe-Pfad> --registry-key <IDE-Registry-Key>` eine Standard-IDE verwenden. Das Werkzeugargument hat Vorrang.

Beispiel für `ide_status`:

~~~json
{"ide":{"bds_path":"C:\\Program Files (x86)\\Embarcadero\\Studio\\37.0\\bin\\bds.exe","registry_key":"Software\\Embarcadero\\BDS\\37.0"}}
~~~

Der DAI-Schalter in Delphi meldet diese IDE an oder ab. Bestehende HTTP-Endpunkte bleiben dabei erreichbar. Werkzeuge für eine gerade
geschlossene IDE liefern bis zur erneuten Anmeldung einen Fehler. Nach einem Verbindungsabbruch prüft der Client den Zustand vor einer Wiederholung.

Beim Öffnen des DAI-Iconmenüs werden sichtbare und wartende Hints abgebrochen und der sichtbare Mauszeiger auf den Pfeil gesetzt.
Die Cursorwahl der IDE bleibt dabei unverändert; spätere Mausnachrichten bestimmen wieder den passenden Zeiger.

## Deklarationsindizes

`ide_status` und `projects_list` enthalten unter `indexes` kompakte Hinweise für `delphi`, `getit`, `group` und das aktive `project`.
Jede Projektzeile in `projects_list` enthält zusätzlich unter `index` den Status ihres eigenen Projektindexes, auch bei inaktiven Projekten.
Die Hinweise umfassen `exists`, `state`, `indexed_at` und `freshness: "unknown"`; vorhandene Quellen werden dabei nicht auf Änderungen geprüft.
Ungespeicherte Projektzeilen oder nicht abfragbare Zusatzinformationen können `null` liefern; ein fehlgeschlagener Indexzugriff verhindert die Basisantwort nicht.
Die Abfragen erstellen keinen Index, zählen keine Deklarationen und lesen keine Quelltexte. Ausführliche Angaben bleiben über `project_index_status` verfügbar.

Das DAI-Iconmenü enthält ganz unten, nach den IDE-/Projektberechtigungen und einem eigenen Trennstrich, Einträge für Delphi/ToolsAPI, GetIt, Projektgruppe und aktuelles Projekt.
Fehlende Projekt-/Gruppenindizes sind deaktiviert; **Indizes verwalten …** bleibt zum Erstellen erreichbar. Das nicht modale Fenster
zeigt Datum, Zustand, Datei-/Symbolanzahl und die Größe der SQLite-Indexdatei in KB oder MB. Zahlen verwenden die regionalen
Tausendertrennzeichen. Die ausgewählte Zeile bestimmt das Ziel aller Indexaktionen. Der gemeinsame Button heißt bei fehlendem Index
**Index erstellen**, bei vorhandenem Index **Aktualisieren**. Eine zusätzliche Bereichsauswahl ist nicht erforderlich.
Ohne gespeichertes Projekt-/Gruppenziel sowie während eines Aufbaus bleiben Änderungen gesperrt.
Erstellen/Aktualisieren starten ausdrücklich Hintergrundaufträge; Suchen und IDE-Start tun dies nicht.

**Fehlerdetails …** oder ein Doppelklick auf den Index öffnen einen lesbaren, kopierbaren Bericht mit vollständigen Dateipfaden und Gründen.
Die Berichte liegen dauerhaft in der jeweiligen SQLite-Datei: auch Abschlusszustand, allgemeiner Fehler-/Abbruchgrund sowie Start-/Endzeit
bleiben nach einem IDE-Neustart erhalten. Ein unerwartet unterbrochener Aufbau ohne aufgezeichnete Ursache wird entsprechend erklärt.
Für alte Aufbauten lassen sich damals nicht gespeicherte Fehlerursachen nicht nachträglich wiederherstellen; die nächste Aktualisierung erfasst sie.
Fehlerberichte werden erst beim Öffnen geladen und während eines laufenden Aufbaus gesperrt, damit keine unterschiedlichen Stände vermischt werden.
Globale Fehler nennen die Verarbeitungsphase und den ursprünglichen Ausnahmegrund. Konnte der aktuelle Bericht nicht gespeichert werden,
zeigen die Details die noch verfügbaren Daten des IDE-Laufs mit einem entsprechenden Hinweis; ältere Berichte verdrängen diesen Fehler nicht.

Projektindizes liegen in `.dai` neben der Projekt-/Gruppendatei: `{Projektname}.projectindex.{Kennung}.sqlite` beziehungsweise
`{Gruppenname}.groupindex.{Kennung}.sqlite`. Punkte im Basisnamen bleiben erhalten. Die Kennung sind die ersten 16 Zeichen des SHA-256-Hashes
über den normalisierten, kleingeschriebenen vollständigen Pfad der Projekt-/Gruppendatei. Diese generierten Daten sollten im jeweiligen Repository
ignoriert werden. Das Unterverzeichnis entsteht erst beim ausdrücklich angeforderten Aufbau; `{Projektname}.dai.permissions.json` bleibt neben der Projektdatei.
Vorhandene Dateien nach dem früheren Namensschema bleiben unberührt; DAI verwendet für neue Aufbauten und Abfragen das neue Schema.
SDK-/GetIt-Indizes liegen unter `%LOCALAPPDATA%\DelphiAI\DAI\Indexes`, getrennt nach Quellverzeichnissen. Quellen bleiben unverändert. Gemeinsame Dateien werden anhand des Pfades dedupliziert; Aktualisierung verarbeitet nur geänderte
Inhaltshashes erneut. Aktuelle Editorpuffer haben Vorrang. Unterbrochene oder teilweise fehlgeschlagene Aufbauten bleiben als `incomplete` erkennbar.

Die Verarbeitung bündelt bis zu 32 Dateien: Ein kurzer IDE-Aufruf erfasst Berechtigungen und aktuelle Editorpuffer;
Dateilesen, Decodierung, Hash und Parser laufen im Hintergrund. SQLite bestätigt die Ergebnisse je Paket statt je Datei.
Eine fehlerhafte Datei wird innerhalb des Pakets einzeln zurückgerollt; abgeschlossene Pakete bleiben bei Abbruch erhalten.
Interne Schreibbefehle laufen direkt im Indexthread. Die Zwei-Sekunden-Grenze gilt weiterhin für frei übergebene SQL-Abfragen;
deren Autorisierung und SQLite-Abbruchprüfung bleiben aktiv.
FireDAC-LockWait aktiviert die konfigurierte SQLite-Sperrwartezeit von fünf Sekunden, damit kurze parallele Lesezugriffe einen Commit nicht sofort abbrechen.
Das frühere zusätzliche 2-MiB-Indexlimit entfällt. Es gilt das gemeinsame Textlimit von 16 MiB pro Datei; große Dateien werden einzeln gelesen.
Kleine Dateien werden nach einem Speicherbudget gebündelt; auch stark vergrößerte ungespeicherte Editorpuffer begrenzen das Paket.

Der lokale Parser erfasst Unit-Interface-Deklarationen mit Dateihash, Signatur, Anfangs-/Endzeile und vier Textfeldern:
`members_private`, `members_protected`, `members_public`, `members_published`. `strict` wird bei der Gruppierung ignoriert.
Methodenparameter bleiben zusammenhängende Signaturen; Properties behalten Name, Indizes und Typ ohne Getter-/Setter-Namen.
Der Index ist lexikalisch: Präprozessorzweige, Includes und unterschiedliche Projekt-Defines werden nicht compilergetreu aufgelöst.
Jede Suche warnt deshalb vor möglichen späteren oder ungespeicherten Änderungen. Vor Verwendung den aktuellen Quelltext lesen.
Ändert sich die Projektzuordnung einer Gruppe, erhält der vorhandene Index den Zustand `outdated` mit `requires_update: true`.
Suchen und SQL-Abfragen verlangen dann eine ausdrückliche Aktualisierung; Daten entfernter Projekte werden nicht weiter zurückgegeben.

Projekt- und Gruppenindizes erfordern Leserechte, Aufbau und Löschen zusätzlich Schreibrechte. In einer gespeicherten Gruppe gelten die Rechte der Gruppe für alle Mitglieder.
Delphi-/GetIt-Indizes sind frei lesbare Referenzen; Änderungen an diesen gemeinsamen DAI-Caches benötigen globale IDE-/DAI-Änderungsrechte.
Die Statusübersicht und der OTA-KI-Providerstatus bleiben frei lesbare Metadaten.
Projekt-/Gruppen-Auftragsstatus über MCP enthält Fehlerzahlen, aber keine Dateilisten oder Fehlertexte aus dem Projekt.
Die vollständigen gespeicherten Fehlerberichte sind über die lokale Indexverwaltung zugänglich.

| MCP-Werkzeug | Zweck |
| --- | --- |
| `project_index_status` | Bereiche mit Pfad/Datum/Zustand und Dateigröße (`size_bytes`); mit `request_id` Auftrag abfragen. |
| `project_index_build` | Ausdrücklicher Aufbau oder Aktualisierung; `scope`: `project`, `group`, `delphi`, `getit`. |
| `project_index_delete` | Gewählten Index samt SQLite-Nebendateien löschen. Laufende Aufträge sperren Löschen. |
| `symbols_search` | Namen, Signaturen und gewünschte Sichtbarkeit durchsuchen; begrenzte Ergebniszahl. |
| `symbols_query` | Parameterisierte, ausschließlich lesende SELECT/WITH-Abfrage; maximal 1.000 Zeilen und zwei Sekunden Laufzeit. |
| `ide_ai_status` | OTA-KI-Provider und aktivierte Chat-/Instruction-Funktionen lesen. Keine Modellanfrage. |

Fehlende Indizes melden `index_missing` und den möglichen Aufbauaufruf. Die KI entscheidet, ob sich ein Aufbau lohnt.
Direkte SQLite-Zugriffe dürfen den gemeldeten Pfad ausschließlich lesend verwenden. Erstellen, Ändern und Löschen erfolgen über DAI.
SQLite wird über Standard-FireDAC-Pakete statisch eingebunden; eine separate SQLite-DLL oder Diagrammkomponente ist nicht erforderlich.

Der OTA-KI-Statusadapter nutzt in Delphi13 `ToolsAPI.AI` und erkennt aktivierte Smart-CodeInsight-Verbindungen. Der lokale Parser benötigt
keinen KI-Provider und sendet keine Quellen an einen Modelldienst. Delphi11/12-Builds melden den Statusadapter als nicht unterstützt.
Ein separater DelphiLSP13-Test bestätigt `textDocument/documentSymbol` für Struktur, Signaturen und Bereiche; Sichtbarkeit und Vorfahren fehlen.
`workspaceSymbolProvider` wird nicht angeboten. Ein produktiver LSP-Indexadapter ist noch nicht angeschlossen.
Die reproduzierbare Probe `Scripts/Test.DelphiLSP.py` verwendet eine virtuelle Unit und verändert keine IDE-/Projektkonfiguration.
Siehe [unabhängiger DelphiLSP-Betrieb](https://docwiki.embarcadero.com/RADStudio/Florence/en/Using_DelphiLSP_Code_Insight_with_Other_Editors)
und [LSP Document Symbols](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#textDocument_documentSymbol).

## Lokale Nutzungszähler

DAI zählt bekannte Toolaufrufe je lokalem Kalendermonat unter
`HKCU\Software\DelphiAI\DAI\UsageLog\YYYY_MM`, beispielsweise `2026_10`.
Jeder Toolname ist ein `REG_QWORD`-Wert mit der Anzahl seiner Aufrufversuche, einschließlich fehlgeschlagener oder verweigerter Aufrufe.
Die Zähler gelten gemeinsam für alle Delphi-Versionen, Profile und Architekturen. Auch `dai_start` zählt seine drei Werkzeuge;
die weiterleitende STDIO-Brücke zählt HTTP-Aufrufe nicht zusätzlich. Argumente, Dateiinhalte, Ergebnisse und Zugangsdaten werden nicht gespeichert.
Technische MCP-Anfragen wie Initialisierung, Discovery, Ping, Werkzeuglisten, Notifications und Sitzungsende sowie unbekannte Toolnamen zählen nicht.
Die Zählung ist unabhängig vom optionalen Zugriffsprotokoll in den IDE-Meldungen. Bei Statistikfehlern bleibt der Toolaufruf nutzbar;
ein Zählschritt kann bei gesperrter oder nicht verfügbarer Registry ausfallen.

Status- und Orientierungsaufrufe erhöhen ihren Zähler, verlängern aber nicht die gelbe/orange Aktivitätsanzeige:
`ide_status`, `projects_list`, `open_files_list`, `project_files_list`, `reference_roots_list`, `code_insight_status`,
`debugger_status`, `package_is_installed`, `project_options_configurations` und Registrierungsstatusabfragen.
Verzeichnislisten ohne `content_query` bleiben ebenfalls still. Inhaltsfilter, Dateiinhalte, Quelltextsuchen, Debuggerwerte,
Optionswerte und Änderungen lösen die Aktivitätsanzeige aus. `project_context` bleibt nur mit `include_compiler_options: false` still.
Verbindungsaufbau und Sitzungsende beeinflussen das Symbol nicht mehr. Die Zeitfenster von 15 Sekunden und 15 Minuten bleiben erhalten.

Unter den DAI-Optionen öffnet **Nutzungszähler in der Registry öffnen** den Registrierungs-Editor direkt am gemeinsamen Pfad.
Dabei werden Einstellungsentwürfe weder geprüft noch gespeichert. Windows kann seine normale Benutzerkontenabfrage anzeigen.
Die Zähler lassen sich dort zunächst direkt ansehen; eine Auswertung oder Übertragung findet nicht statt.
Für später vorgesehen sind ein ausdrücklich ausgelöster Statistik-Upload an den Entwickler sowie eine kurze Liste und Grafik häufig genutzter Tools.
Eine solche Grafik soll ohne zusätzliche installierte Komponenten wie TChart auskommen.

## Berechtigungen

Die Optionen zeigen sechs Funktionsgruppen. Fünf davon sind einstellbar:

| Gruppe | Global | Pro Projekt oder Projektgruppe |
| --- | --- | --- |
| Delphi-/GetIt-Referenzen und IDE-Informationen lesen | Immer erlaubt, deaktiviertes Auswahlfeld | – |
| IDE-/DAI-Einstellungen ändern, einschließlich Clientregistrierung und IDE-Steuerung | Einstellbar | – |
| Projektdateien und Projektoptionen lesen | Standard | Default oder Ausnahme |
| Projektdateien und Projektoptionen schreiben | Standard | Default oder Ausnahme |
| Kompilieren | Standard | Default oder Ausnahme |
| Ausführen und Debuggen | Standard | Default oder Ausnahme |

Die erste Zeile umfasst Delphi-Sourcen, ToolsAPI, Samples und GetIt sowie IDE-Optionsnamen und Status-/Projektübersichten.
Zusätzliche schreibgeschützte Verzeichnisse haben die globale Checkbox **Lesen immer erlaubt** (standardmäßig aus).
Ohne diese Freigabe gilt dort das Leserecht des zugeordneten bzw. aktuellen Projekts. Alle Referenzverzeichnisse bleiben schreibgeschützt.
Bereits in Delphi geladene Dateien dürfen die Projektrechte verwenden, auch außerhalb des Projektordners. `file_open` und `file_activate`
können weitere Dateien nur aus dem Arbeitsbereich oder den freigegebenen Referenzen öffnen. Referenzen bleiben schreibgeschützt.
Die Prüfung gilt auch bei Angabe von Zeile und Spalte.

Projektoptionen verwenden dieselben Rechte wie Projektdateien. Ein neues Projekt erstellen oder öffnen verwendet die globalen Projektschreibrechte.
Als geladen gelten auch Projektgruppe und Projekte ohne Editor-Tab, einschließlich GROUPPROJ/BDSGROUP/BPG, DPROJ und tatsächlichem DPR/DPK
sowie über die OTA zugeordneten PAS-/DFM-/FMX-Dateien. `open_files_list` erfasst zusätzlich weitere Modul-Editoren und eigenständige Textpuffer.
Andere Projektmitglieder sind allein durch ihre Projektzugehörigkeit nicht geladen.
Geladene Dateien werden im aktuellen IDE-Puffer bearbeitet. Fehlt ein lesbarer oder schreibbarer IDE-Puffer, meldet DAI dies, statt auf die
Festplatte auszuweichen. Geladene Projekt-/Gruppenmodelle dürfen über `file_write` auch mit Textpuffer nicht geändert werden; Projektoptionen
verwenden `project_options_read`, `project_option_set` und `project_option_remove`. DPR/DPK lassen sich bei Bedarf mit `file_open` anzeigen.
Nur nachweislich geschlossene Dateien werden bei `save: true` auf dem Datenträger geändert; der geladene Zustand wird direkt vor dem Schreiben
erneut im IDE-Thread geprüft. Ein korrektes `expected_sha256` erlaubt kein Umgehen des geladenen IDE-Zustands.
Diese Wahl des Schreibwegs verändert die benötigte Berechtigung nicht.

`file_open`, `file_activate`, `file_write` und `file_edit` sperren die Berechtigungsdateien aller Projekte und die bekannten
KI-Clientkonfigurationen unabhängig davon, ob die Datei bereits in der IDE geöffnet ist oder zu einer DAI-Registrierung gehört.
Das betrifft unter anderem `*.dai.permissions.json`, die Client-Verzeichnisse `.codex`, `.claude`, `.gemini`, `.lmstudio` und `.openclaw`,
MCP-Konfigurationen wie `.mcp.json` und die von DAI berücksichtigten abweichenden Registrierungspfade.
DAI prüft auch den aufgelösten Dateinamen. Alternative Datenströme, symbolische Links auf einzelne Dateien und Dateien mit mehreren Hardlinks bleiben gesperrt.
Die normalen Leserechte bleiben bestehen. Die getrennten Registrierungsfunktionen benötigen weiterhin die globale Berechtigung für IDE-Änderungen.

Unbekannte Werkzeugargumente werden vor der Projektzuordnung zurückgewiesen. Compiler-Direktaufrufe erfordern globale Kompilierrechte und eine Einmalfreigabe in der IDE.
Debuggerauswertungen und ihre Ergebnisabfragen verwenden globale Ausführungsrechte, weil die aktive Projektauswahl den Debuggee nicht sicher zuordnet.

Der Fragedialog bietet **Nie erlauben**, **Verweigern**, **Nur diesmal**, **Für diese Session** und **Immer erlauben**.
Die Checkbox **Auswahl für globales Setting** wählt den globalen Standard statt einer Projektentscheidung.
Globale Änderungen setzen die entsprechende Ausnahme des aktuellen Projekts oder der Gruppe auf **Default** und entfernen die zugehörige Laufzeitentscheidung.
IDE-Einstellungen haben ausschließlich einen globalen Bereich. Ohne Projekt ist der globale Bereich vorgegeben.

### Verknüpfte Verzeichnisse

Unter **Berechtigungen → Verzeichnisse für Lese- und Schreibzugriffe** gilt **Verzeichnisverknüpfungen folgen (global)** für alle Projekte
im jeweiligen Delphi-Profil. Die Option ist standardmäßig aus und wirkt nach dem Speichern auf Dateiwerkzeuge, Projektpfade, Suche und Index.

Bei einem verschobenen Desktop mit direktem Pfad wie `D:\Benutzer\Desktop` genügt die normale Ordnerfreigabe. Für einen gemeinsam genutzten Quellordner kann eine Junction etwa `Projekt\Lib` mit `D:\Shared\Lib` verbinden.
Bei aktivierter Option gelten die Rechte am Pfad `Projekt\Lib` auch für den Zielordner und seine Unterordner. Das schließt Verknüpfungen ein,
die später innerhalb eines freigegebenen Ordners hinzukommen. Daher nur einschalten, wenn alle dort schreibberechtigten Personen vertrauenswürdig sind.

DAI folgt dabei Junctions und symbolischen Verzeichnislinks. Bei rekursiven Suchen wird dasselbe physische Verzeichnis pro Suchlauf nur einmal besucht.
Datei-Symlinks bleiben gesperrt. Für Berechtigungsdateien und die Registrierung von KI-Clients gilt die strikte Pfadprüfung auch bei aktivierter Option.

### Welche Berechtigungen gelten?

| In Delphi geöffnet | Maßgebliche Einstellung |
| --- | --- |
| Gespeicherte Projektgruppe | Die Gruppe bestimmt die Rechte und zusätzlichen Verzeichnisse für alle ihre Projekte. Der Wechsel des aktiven Projekts ändert diese Auswahl nicht. |
| Einzelnes Projekt mit eigenen Rechten oder eigenen Verzeichnissen | Das Projekt verwendet seine eigenen Einstellungen. |
| Einzelnes Projekt ohne eigene Einstellungen | DAI verwendet die erste lokal gemerkte Gruppe, sofern die gespeicherte Gruppe das Projekt nachweislich noch enthält. Andernfalls gelten die globalen Vorgaben. |

Dauerhafte Rechte stehen neben der jeweiligen Datei. So können `Demo.dai.permissions.json` für `Demo.dproj` und
`Demo.groupproj.dai.permissions.json` für `Demo.groupproj` nebeneinander liegen (Schema 2).

DAI merkt sich die erste bestätigte Zuordnung beim Öffnen einer gespeicherten Gruppe im lokalen Delphi-Profil.
Dadurch entsteht beim bloßen Öffnen keine neue Berechtigungsdatei im Projekt. Die automatisch von Delphi erzeugte, ungespeicherte Gruppe
zählt nicht. Gehört ein Projekt zu mehreren Gruppen, bleibt die erste Verknüpfung für den Einzelstart bestehen. Die Mitgliedschaft muss
aus der gespeicherten `.groupproj` hervorgehen. Lässt sie sich nicht belegen, übernimmt DAI keine Rechte über diesen Verweis.

Beim Ändern der Gruppenrechte oder der Gruppenverzeichnisse fragt DAI für Projekte mit eigenen Einstellungen nach.
Die gleiche Wahl erscheint, wenn die bisherige Gruppe fehlt oder das Projekt aus ihr entfernt wurde und eine andere Gruppe verfügbar ist.

- **Gruppenrechte auch beim Einzelstart nutzen** ersetzt die eigenen Projektregeln und Verzeichnisse durch einen Verweis auf die aktuelle Gruppe (`permission_group`).
- **Beibehalten und nicht mehr fragen** erhält die bisherigen Rechte und merkt die Ausnahme für diese Gruppe in `ignored_group_checks`.
- **Diesmal beibehalten** lässt die Einstellungen unverändert. Bei der nächsten Änderung fragt DAI wieder.

Ein Verweis aus der Berechtigungsdatei allein genügt nicht. Er muss zur lokalen Zuordnung passen.

DAI prüft Berechtigungen beim Laden. Bei fehlender oder ungültiger Bestätigung fragt die IDE, ob die angezeigten Rechte übernommen werden sollen.
Die [lokale Bestätigung](docs/PermissionSignatures.md) gilt für dieses Windows-Konto über alle Delphi-Versionen und IDE-Profile hinweg.
Globale Rechte liegen unter `HKCU\Software\DelphiAI\DAI\PermissionsV2`. DAI übernimmt bisherige Profilrechte nach ausdrücklicher Bestätigung.
„Default“ erbt den globalen Standard. Eine explizite Projektvorgabe hat Vorrang vor globalen dauerhaften und Laufzeitfreigaben.
„Verweigern“, „Nur einmal“ und „Session“ sind Laufzeitentscheidungen; „Nie“, „Nachfragen“ und „Immer“ werden gespeichert.
Die Optionsseite zeigt globale Werte und Projekt-Ausnahmen nebeneinander. Änderungen bleiben bis zum Speichern ein Entwurf; Abbrechen verwirft sie.

### Verzeichnisse für Lese- und Schreibzugriffe

Die Verzeichnisfreigaben legen fest, wo DAI arbeiten darf. Zusätzlich gelten die jeweiligen Lese- und Schreibrechte.

- **Global** erlaubt absolute Ordnerpfade, je einen pro Zeile. Der persönliche Delphi-Projektordner ist standardmäßig aktiviert und lässt sich abwählen.
- **Projekt oder Gruppe** erlaubt zusätzliche absolute oder relative Ordner. Relative Angaben beziehen sich immer auf den Ordner der Projekt- oder Gruppendatei.
  Für den gesamten Arbeitsbereich lässt sich die Grenze um eine (`..\`) oder zwei Ebenen (`..\..\`) nach oben verschieben.
  Eine Freigabe des ganzen Benutzerprofils, Laufwerks oder einer ganzen Netzwerkfreigabe ist ausgeschlossen.
- DAI speichert diese Verzeichnisse und die erste Gruppenzuordnung pro Windows-Benutzer unter `HKCU\Software\DelphiAI\DAI\PermissionsV2\Workspace`.
  Das Kopieren eines Projekts überträgt damit keine zusätzlichen Verzeichnisfreigaben.
- Für `project_create`, `project_open` und das Anlegen neuer Projekt- oder Gruppendateien zählen nur die globalen Verzeichnisfreigaben.
  Bei einer Gruppe prüft DAI auch deren Projektpfade. Liegt ein Pfad außerhalb oder bleibt die Projektliste unklar, fragt DAI vor dem Wechsel in der IDE nach.
- Für einzelne externe Dateien können `file_read`, `file_write`, `file_edit`, `unit_create` und `form_unit_create` eine einmalige Zustimmung in der IDE anfordern.
  Sie gilt nur für den angezeigten Vorgang. `file_open` und `file_activate` erhalten dadurch keinen dauerhaften Zugriff.
  Geschützte Konfigurationen bleiben für das Öffnen und Ändern gesperrt. Schreibgeschützte Referenzen behalten ihren Schutz.
- Für `source_search` kann ein zusätzlich freigegebener Ordner ausdrücklich als `directory` angegeben werden. Die Standardsuche erweitert sich dadurch nicht.

Tooltip und Dropdown des DAI-Buttons zeigen **IDE : ...** sowie **Projekt : ...** oder **Projektgruppe : ...**.
„lesen“, „schreiben“ und „Vollzugriff“ fassen die verfügbaren Stufen zusammen; Vollzugriff benötigt zusätzlich Kompilieren und Ausführen.
Bei fehlendem Leserecht steht „gesperrt“ bzw. „nachfragen“, ohne aktives Projekt „kein Projekt“.
Chatgebundene Freigaben gelten weiterhin nur für den jeweiligen Chat; die Toolbar zeigt die allgemeine Freigabe des Bereichs.
Beide Menüeinträge öffnen die DAI-Einstellungen.

## Projekt- und Chat-Sessions

Eine Session-Freigabe besitzt den Schlüssel:

```text
<Projekt- oder Gruppendatei> + <Codex threadId oder MCP-Session-ID> + <Funktionsgruppe>
```

Beim Schließen eines einzeln geöffneten Projekts erlöschen auch die über einen Gruppenverweis verwendeten Laufzeitfreigaben.
Solange die gespeicherte Gruppe geöffnet bleibt, bleibt ihre gemeinsame Freigabe beim Schließen eines einzelnen Mitglieds erhalten.
Beim Schließen einer Projektgruppe oder der IDE werden alle Laufzeitfreigaben
verworfen. Ein anderer Codex-Chat erhält daher keine Freigabe aus einem vorherigen Chat, sofern Codex die `threadId` mitsendet.
Bei einer expliziten Projekt- oder Dateiangabe wird die Berechtigung dem zugehörigen geöffneten Projekt zugeordnet. Für eine gespeicherte Gruppe genügt die gemeinsame Freigabe. Ohne gespeicherte Gruppe prüft DAI die beteiligten Projekte einzeln.

## Datei- und Editorzugriffe

Für geöffnete Dateien ist immer der aktuelle `IOTASourceEditor` maßgeblich. Das gilt auch dann, wenn das MCP-Werkzeug die Datei über ihren
Festplattenpfad adressiert. Schreibvorgänge ändern nur die ermittelten Unterschiede über einen gemeinsamen Undo-fähigen `IOTAEditWriter`; unveränderte Bereiche bleiben stehen.
Das gilt auch bei vollständig übergebenem `file_write`-Inhalt. Delphi verwaltet den Undo-Verlauf; beim Speichern behandelt die IDE die Dateicodierung.
Vor und nach einem Schreibvorgang setzt DAI den Cursor der passenden Editoransicht an den Anfang der ersten Änderung, damit Rückgängig dorthin zurückführt.
Die IDE rechnet UTF-8-Offsets und Tabulatorspalten selbst um. Identischer Inhalt bewegt den Cursor nicht.
Die vorhandene Anzahl abschließender Zeilenumbrüche bleibt bei Inhaltsänderungen erhalten. Beabsichtigte Schlussleerzeilen dienen etwa der
Cursornavigation hinter `end.` und werden nicht pauschal gekürzt oder ergänzt. Änderungen daran müssen ausdrücklich beauftragt sein.
`save: false` setzt einen vorhandenen Editorpuffer voraus. Für geschlossene Dateien ist `save: true` ausdrücklich erforderlich.

`file_read` und `reference_file_read` verwenden standardmäßig `interfaces_only: true`. Bei `.pas`-Units liefern sie den Text vor dem echten
`implementation`-Schlüsselwort. Für vollständige Änderungen immer mit `interfaces_only: false` und `maximum_characters: 0` lesen.
`implementation_omitted` zeigt den tatsächlichen Schnitt, `truncated` ausschließlich das Zeichenlimit; nur `content_complete: true` bestätigt
den vollständigen aktuellen Inhalt. `original_characters` und `sha256` bleiben auf diesen vollständigen Inhalt bezogen (`sha256_scope: complete_content`);
`view_characters` zählt die gewählte Ansicht vor dem Zeichenlimit. Der Hash einer Interfaceansicht macht ihren Text nicht zum vollständigen Schreibinhalt.

Für kleine Änderungen bevorzugt `file_edit` verwenden. `expected_sha256` ist verpflichtend und stammt aus dem vollständigen aktuellen `file_read`.
`edits` enthält eine oder mehrere exakte Ersetzungen mit `old_text` und `new_text`. Jeder nichtleere `old_text` muss im ursprünglichen Puffer genau
einmal vorkommen; bei Bedarf eindeutige Kontextzeilen mitgeben. Alle Ersetzungen beziehen sich auf denselben ursprünglichen Inhalt und dürfen sich
nicht überschneiden. Einfügen erfolgt mit einem Kontextblock, Löschen mit leerem `new_text`. DAI prüft alle Blöcke vor der Änderung.
`save` ist standardmäßig `false`; Berechtigungen, Konfliktschutz, Strukturprüfung und DFM-/Projektmodellgrenzen gelten wie bei `file_write`.

```json
{
  "file": "C:\\Projekt\\Unit1.pas",
  "expected_sha256": "<sha256 aus file_read>",
  "edits": [{"old_text": "  Count := 1;", "new_text": "  Count := 2;"}],
  "save": false
}
```

Vor jedem vollständigen `.pas`-Ersetzen prüft DAI lexikalisch Unit-Kopf, `interface`, `implementation` und abschließendes `end.`.
Unvollständige Inhalte, unterminierte Kommentare/Strings und versehentlich zurückgeschriebene Interfaceansichten werden vor jeder Mutation abgewiesen.
Leere Interfaces mit gültigem Unit-Abschluss bleiben erlaubt. Diese Strukturprüfung ersetzt keinen Delphi-Compiler und wertet keine Präprozessorsymbole aus.

Geschlossene Dateien erfordern `save: true` und einen freigegebenen Pfad oder eine Einmalbestätigung. Bei vorhandenen Dateien behält DAI
einheitliches CRLF beziehungsweise LF bei. Für neue Dateien bleibt ein bereits einheitliches CRLF oder LF aus dem übergebenen Inhalt erhalten. Gemischte
Zeilenenden sowie alleinstehendes CR werden auf das vorhandene einheitliche Format normalisiert; fehlt ein eindeutiges Format, wird CRLF verwendet. Es gibt
keine projektweite oder repositoryweite Umstellung zwischen CRLF und LF.

Für `.pas` gilt: Neue Dateien werden standardmäßig als UTF-8 mit BOM angelegt. Vorhandene Dateien behalten ANSI beziehungsweise ihre BOM-basierte
Codierung. Reicht die aktuelle ANSI-Codepage für den neuen Inhalt nicht aus, wird eine vorhandene ANSI-PAS-Datei auf UTF-8 mit BOM angehoben. Eine
PAS-Datei ohne BOM wird entsprechend dem Verhalten der Delphi-IDE als ANSI interpretiert, nicht als UTF-8 ohne BOM.

Bei `file_write` und `file_edit` berücksichtigt DAI für Pascal-Sourcen die Option „Tabulatorzeichen verwenden“ und die Tabstopps der Zieldatei.
Ist die Option ausgeschaltet, werden führende Tabs in Code-Einrückungen in die entsprechende Anzahl Leerzeichen umgewandelt. Für geladene Dateien
zählen die Optionen ihres Editorpuffers, sonst die dateitypspezifischen IDE-Optionen. Bei eingeschalteter oder nicht ermittelbarer Option bleiben Tabs erhalten.
Tabs nach `///`, innerhalb von Kommentaren und Stringliteralen einschließlich mehrzeiliger Strings bleiben erhalten. Eine globale Tab-Ersetzung findet nicht statt.
`indentation_normalized` in der Antwort zeigt eine solche Einrückungsanpassung an. Numerische Tabbreiten von 1 bis 256 werden unterstützt;
bei benutzerdefinierten Tabstopplisten oder nicht eindeutig interpretierbaren Einstellungen bleiben Tabs erhalten.

Die PAS-Codierungsregeln gelten ausdrücklich nicht für DFM-Dateien. DAI überschreibt DFM-Dateien niemals direkt auf dem Datenträger, sondern bearbeitet sie nur im
IDE-Textpuffer. Delphi entscheidet anschließend beim Speichern anhand der enthaltenen Property-Werte selbst, ob die DFM als ANSI oder UTF-8 gespeichert
wird. Ist kein DFM-Textpuffer verfügbar, wird der Schreibvorgang abgelehnt; bei Bedarf ist vorher `form_show_as_text` aufzurufen.
Rohe Unicode-Zeichen in DFM-/FMX-Stringliteralen werden über die native Formularserialisierung als `#nnn` normalisiert, damit der Designer
UTF-8-Bytes nicht als ANSI-Zeichen übernimmt. `sha256` beschreibt anschließend den tatsächlichen Editorpuffer. Der Textmoduswechsel schützt
die PAS-Unit durch Vergleich ihres vollständigen Editorinhalts mit der gespeicherten Datei; alleinige DFM-Änderungen verhindern den Wechsel nicht.

`file_read` liefert zusätzlich `encoding` und `line_ending`. `file_write` meldet außerdem die ursprüngliche und die nach dem Schreibvorgang verwendete
Codierung sowie die ursprüngliche und resultierende Art des Zeilenumbruchs.

## Quelldateien und Referenzen finden

`source_search` sucht mit `query` wörtlichen Text, etwa `IOTADebuggerServices` oder `TButton`; `use_regex: true` interpretiert die Abfrage als RegEx.
Treffer liefern Datei, Zeile, Spalte und Ausschnitt. Ohne die neue Option bleibt die bisherige wörtliche Suche erhalten.
`interfaces_only` ist standardmäßig `true`: Pascal-Units werden vor der Suche ab dem echten `implementation`-Schlüsselwort abgeschnitten.
Treffer und Ausschnitte können deshalb keinen nachfolgenden Implementierungscode enthalten; ursprüngliche Zeilen und Spalten bleiben erhalten.
Für Methodenrümpfe und Verwendungen dort `interfaces_only: false` setzen. Kommentare, Direktiven, Strings und escaped identifiers lösen keinen Schnitt aus.
Andere Dateitypen sowie Inhalte ohne erkannten Unit-/Interface-Kopf bleiben unverändert. Die Filterung erfolgt lexikalisch ohne Compiler-Präprozessor.
Die Antwort nennt den angeforderten Modus und `implementation_files_omitted`, die Zahl tatsächlich gekürzter Dateien.
`scope` wählt `project`, `group`, `references` oder `all` (Standard); `project`, `directory` und `file_patterns` grenzen die Suche ein.
`filename_regex` prüft zusätzlich den Dateinamen ohne Verzeichnis; der bisherige Dateifilter und die RegEx müssen beide passen.
Aktuelle Editor- und Designerpuffer haben Vorrang vor Dateien auf dem Datenträger. Die Standardmuster sind `*.pas`, `*.inc`, `*.dpr` und `*.dpk`.
Dateimuster verwenden ausschließlich `*` und `?` auf dem Dateinamen, höchstens 100 Muster mit jeweils 256 Zeichen; Zeichenklassen werden abgelehnt.
`case_sensitive` ist standardmäßig `false` und gilt für den Suchtext sowie `filename_regex`. Die bisherigen Dateimuster bleiben unabhängig davon
ohne Beachtung der Groß-/Kleinschreibung. `whole_word` prüft bei wörtlicher und RegEx-Suche die Bezeichnergrenzen um den gesamten Inhaltstreffer.

Beispiel für `source_search`: Button-/Edit-Typen in den vollständigen DAI-Units suchen:

```json
{
  "query": "T(Button|Edit)",
  "use_regex": true,
  "scope": "project",
  "file_patterns": ["*.pas"],
  "filename_regex": "^h5u\\.DAI\\..*\\.pas$",
  "whole_word": true,
  "interfaces_only": false
}
```

`directory_files_list`, `project_directory_files_list` und `reference_files_list` unterstützen ebenfalls `filename_regex` sowie optional
`content_query`. Der Inhaltsfilter ist wörtlich; mit `content_use_regex: true` wird er als RegEx ausgewertet. `case_sensitive` gilt für beide
RegEx-Filter und den wörtlichen Inhaltsfilter; `whole_word` betrifft nur Inhaltstreffer. `search_pattern`, Dateinamen-RegEx und Inhaltsfilter
werden mit UND verknüpft. Der Inhaltsfilter liest den vollständigen aktuellen Editor-/Designertext, sonst die Datei mit ihrer erkannten Codierung.
Er schneidet keine Pascal-Implementierung ab. Nicht lesbare, binäre oder mehr als 16 MiB große Inhalte führen zu einem Fehler mit Dateipfad.

Beispiel für `project_directory_files_list`: DAI-Pascal-Dateien mit einer passenden Klassendeklaration auflisten:

```json
{
  "search_pattern": "*.pas",
  "recursive": true,
  "filename_regex": "^h5u\\.DAI\\..*\\.pas$",
  "content_query": "TDAI\\w+\\s*=\\s*class",
  "content_use_regex": true
}
```

RegEx-Filter suchen auch Teiltreffer; für einen vollständigen Dateinamen `^` und `$` verwenden. In JSON wird jeder RegEx-Backslash als `\\`
geschrieben. Inhalts-RegEx kann mehrere Zeilen umfassen: `(?m)` lässt `^`/`$` an Zeilengrenzen greifen, `(?s)` lässt `.` auch Zeilenumbrüche erfassen.
Ungültige RegEx-Syntax und überschrittene RegEx-Ausführungsgrenzen melden einen Fehler; sie werden nicht als „keine Treffer“ behandelt.
RegEx verwenden Delphis PCRE-Engine mit Unicode-Zeichenklassen, etwa für `\w` und `\d`. `\G` und die Scan-Steuerverben
`(*SKIP)`, `(*COMMIT)`, `(*PRUNE)` und `(*THEN)` werden ausdrücklich abgewiesen. Pro Matchversuch gelten Grenzen
von 100.000 Backtracking-Aufrufen und 256 Rekursionsebenen; zwischen Matchversuchen wird ein Scanbudget von 500 ms geprüft.
`content_use_regex: true` erfordert eine nicht leere `content_query`; ohne Inhaltsabfrage werden Dateien nicht dafür gelesen.

`source_search` endet standardmäßig nach 200 Treffern, 10.000 Dateien oder 5 Sekunden; die Obergrenzen liegen bei 1.000 Treffern, 100.000 Dateien und
30 Sekunden. Dateien über 2 MiB, binäre Inhalte und standardmäßig auch Verzeichnisverknüpfungen werden übersprungen. `truncated`, `limit_reason`, `files_skipped`
und `snapshot_files_skipped` zeigen Grenzen und ausgelassene Dateien an. Eine begrenzte Suche bestätigt nicht die Abwesenheit eines Symbols.
Die Sammlung der IDE-Metadaten wird separat als `preparation_ms` ausgewiesen; deren bestehende OTA-Hauptthreadaufrufe können auf eine beschäftigte IDE warten.
Trefferausschnitte ersetzen nicht das Lesen der tatsächlichen Deklaration mit `file_read` beziehungsweise `reference_file_read`.

`reference_roots_list` zeigt die tatsächlichen Pfade und ihre Aliase. Sämtliche Referenzverzeichnisse sind ReadOnly, auch wenn sie gleichzeitig
in einer Projektgruppe oder im Editor geöffnet sind. `file_write` und die Projekt-/Unit-Ersteller lehnen dort Änderungen ab.
Speichern und Entfernen prüfen außerdem Projekt-, Gruppen- und Begleitdateien, einschließlich `.dproj` und `.dproj.local`.
IDE-Builds prüfen geänderte Editorpuffer, Projektabhängigkeiten und Ausgabeziele vor dem Start. Die globale Einstellung zu Verzeichnisverknüpfungen gilt
auch beim Anlegen neuer Dateien unterhalb einer Junction.

Diese Regeln kontrollieren die DAI-Datei-/Projektoperationen. Ausdrücklich freigegebene Compilerargumente und benutzerdefinierte Buildskripte
laufen ohne Dateisystem-Sandbox; ihre eigenen Dateioperationen kann DAI damit nicht vollständig beschränken.

| Alias | Referenzquelle |
| --- | --- |
| `%BDS%\source` | Delphi-/VCL-/FMX-Quellen der laufenden IDE |
| `%BDS%\source\ToolsAPI` | OpenToolsAPI |
| `%BDS%\Samples` | Öffentlicher Samplesordner der IDE-Version |
| `%BDSCatalogRepositoryAllUsers%` | GetIt für alle Benutzer |
| `%BDSCatalogRepository%` | GetIt im Benutzerprofil |

Die GetIt-Aliase verwenden die Umgebungsvariable, soweit vorhanden, sonst den zur IDE-Version passenden Ordner unter `%PUBLIC%` beziehungsweise
`%USERPROFILE%`. GetIt-Pakete werden dadurch weder eingebunden noch als DAI-Abhängigkeit benötigt.

`project_create` unterstützt `save:false`. Ein VCL-Projekt entsteht dann über die OTA mit Hauptformular und ungespeicherten Projekt-/Unit-/DFM-Puffern.
DAI legt dabei keine Verzeichnisse an und ruft keine Speicherfunktion auf. Ohne `save` gilt weiterhin `true`; spätere IDE-Builds beachten Delphis eigene
Option zum automatischen Speichern. Die tatsächliche Projektdatei und Hauptformpfade stehen in der Antwort.

## IDE- und Anwendungsfenster lesen

`ide_logs_read` liest die vorhandenen Compilerzeilen mit `source: "build"` und das Debugger-Ereignislog mit `source: "events"` getrennt.
Standard sind die letzten 50 Einträge; `last_count` begrenzt auf 1–1000, `index` wählt stattdessen genau eine Zeile mit Index ab 0.
`maximum_characters` begrenzt den übertragenen Text, standardmäßig auf 20.000 Zeichen. `total_count` beschreibt die vorhandene Liste;
`returned_count`, Zeilenindizes, `truncated`, `text_truncated` und `timed_out` zeigen den Umfang und die Grenzen der Antwort.
Die Zeilen bleiben chronologisch. Nicht erstellte oder nicht unterstützte Logkontrollen melden `available: false` und einen Grund, keine angeblich leere Liste.

Die installierten öffentlichen OTA-Interfaces liefern Gruppenmetadaten und Ereignisbenachrichtigungen, aber keine Enumeration bestehender Logzeilen.
DAI liest deshalb die bekannten VCL-Logkontrollen über verifizierte öffentliche Baum-Getter der bereits geladenen Delphi-13-IDE-Bibliothek.
Der Adapter prüft Klassen und Exporte zur Laufzeit, behandelt Nodes nur als opaque Handles und verändert weder Tabwahl, Filter, Auswahl noch Loginhalt.

`ide_windows_list` liest native Fenster der IDE einschließlich MessageBox und TaskDialog sowie verfügbare VCL-Form-/Controlmetadaten.
`debugger_windows_list` verwendet die Windows-Prozess-ID des aktuellen OTA-Debuggerprozesses und liest dessen native Fenster.
Die ToolsAPI liefert keinen allgemeinen Katalog der Fenster des Debuggees; dafür verwendet DAI die WinAPI.

Die Werkzeuge lesen ausschließlich: kein Klick, Schließen, keine Steuernachrichten und kein Fortsetzen des Debuggees. Eigene DAI-Berechtigungsdialoge
und Eingabefeldtexte werden ausgelassen. Grenzen sind 100 Fenster, 500 Controls und 2 Sekunden; `text_status` und `truncated` zeigen fehlende
Texte oder abgebrochene Abfragen. Ein angehaltener oder nicht antwortender Prozess kann seine Controltexte nicht liefern.
VCL-Handles werden nur ausgelesen, wenn sie bereits angelegt sind; DAI erzeugt für die Inspektion keine neuen Fensterhandles.

## Aktive VCL-Dialoge

`ide_dialog_inspect` liest `Screen.ActiveCustomForm`, sofern es sich um einen sichtbaren aktiven modalen VCL-Dialog handelt.
Die Antwort enthält Formklasse/-name, Titel, Controls und Buttons sowie einen 30 Sekunden gültigen `snapshot_token`.
Jedes neue Auslesen ersetzt die vorherige Momentaufnahme.
`ide_dialog_click` betätigt einen sichtbaren aktivierten Button anhand seines tatsächlichen Namens; `ide_dialog_close` setzt `Form.ModalResult`.
Beide Aktionen erfordern globale IDE-Änderungs- und Ausführungsrechte. Zwischen Auslesen und Aktion muss derselbe Dialog aktiv bleiben.
Geschlossene/ersetzte Dialoge, verbrauchte Tokens und ungültige Buttons werden abgewiesen. Nach einem Buttonklick werden keine Formobjekte mehr ausgelesen.
Texte aus Eingabefeldern werden ausgelassen; DAI-Berechtigungsdialoge sind von Auslesen und Aktionen ausgeschlossen. WinAPI-Dialoge sind hier nicht enthalten.

DAI-Builds verwenden den dokumentierten `IOTAProjectBuilder.BuildProject`-Parameter `Wait=False`:
Erfolgreiche Builds warten nicht auf „OK“ im Fortschrittsdialog. Fehler dürfen weiter sichtbar bleiben; die Rückgabe meldet den tatsächlichen Build-Erfolg.
`IOTACompileNotifier` meldet Projekt-/Gruppenstart und -ende, enthält aber keinen Parameter zum Ersetzen des Dialogs.
Debuggernotifier melden unter anderem `nrException`/`psException`; sie garantieren keine Unterdrückung des Exception-Dialogs.

## Projektübersicht

Pro Delphi-IDE-Instanz gibt es eine aktuelle Projektgruppe mit mehreren möglichen Projekten.
`projects_list` liefert deren Basisinformationen in einem Aufruf. Die bisherigen Felder `name`, `file`, `directory`,
`configuration` und `platform` bleiben erhalten; Konfiguration und Plattform gehören jeweils zur aktuellen Auswahl dieses Projekts.

| Feld | Bedeutung |
| --- | --- |
| `active` | Kennzeichnet das aktive Projekt der Gruppe. |
| `output_type` | Aufbereiteter Ausgabetyp: `EXE`, `DLL` oder `Package`. |
| `project_type`, `application_type`, `framework_type` | Unveränderte SDK-Typ- und Frameworkwerte, etwa Console, VCL, FMX oder None. |
| `target_name`, `target_file` | SDK-Zielname und aufgelöster vollständiger Ausgabepfad für die aktuelle Konfiguration und Plattform. |
| `project_version` | Formatversion der DPROJ; keine Produkt- oder Dateiversion. Vor Änderungen am Projektformat beachten. |
| `package.description` | Beschreibung des Packages. |
| `package.usage` | `runtime`, `design_time` oder `runtime_and_design`. |
| `package.build_mode` | `automatic` oder `manual`. |
| `package.registered`, `package.enabled`, `package.loaded` | Registrierung, Aktivierung und tatsächlicher Ladezustand des aktuellen Ausgabeziels in dieser IDE. |

Bei anderen Projekttypen ist `package` gleich `null`. Nicht ermittelbare Zusatzwerte sind ebenfalls `null`; unbekannt bedeutet nicht `false`.
Eine vorhandene BPL bestätigt weder ihre Registrierung noch den Ladezustand; ein registrierter anderer Ausgabepfad bestätigt das aktuelle Ziel nicht.
Die Übersicht aktiviert keine Projekte und verändert keine Optionen. `project_context` liefert bei Bedarf die ausführlicheren Projektdatei-/Compilerinformationen;
`project_options_configurations` bleibt für die vollständige Konfigurationsübersicht verfügbar. Einzelne Optionsabfragen sind für diese Basisinformationen nicht nötig.

## Packages in der IDE verwalten

`package_is_installed` liest den Registrierungs-, Aktivierungs- und Ladezustand eines Packages in der laufenden IDE.
`installed` entspricht `registered`; `enabled` und `loaded` sind eigenständige Zustände. Unbekannte Zustände sind `null`.
Die Abfrage benötigt Leserechte und funktioniert auch bei einer fehlenden BPL oder einem RuntimeOnly-Package.

`package_install` und `package_uninstall` verwenden die öffentliche `IOTAPackageServices210` zum Installieren und Deinstallieren.
Sie erfordern globale IDE-/DAI-Änderungsrechte und Ausführungsrechte. Alle drei Werkzeuge wählen entweder ein geöffnetes Package über `project`
oder einen vollständigen `.bpl`-Pfad über `file`; beide Parameter zusammen werden abgewiesen. Ohne Parameter wird das aktive Package-Projekt verwendet.
Beim Projekt gilt der ausgewertete SDK-Zielpfad der aktuellen Konfiguration und Plattform. Die Werkzeuge aktivieren kein anderes Projekt und führen keinen Build aus;
zum Erstellen der BPL bei Bedarf zuvor `project_compile` verwenden.

Die Installation verlangt eine vorhandene BPL für die Architektur der laufenden IDE und ein DesignTime- oder Run+Design-Package.
RuntimeOnly-Packages werden nicht installiert. Das laufende DAI-Package einschließlich Pfadaliasen sowie feste IDE-Packages sind gegen Änderungen geschützt;
geladene abhängige Packages können eine Deinstallation zusätzlich verhindern. Die Deinstallation löscht die BPL nicht und kann auch eine verwaiste
Registrierung für eine nicht mehr vorhandene Datei entfernen. Die Werkzeuge schreiben keine Package-Registrierung direkt in die Registry.

Die Antworten nennen `file`, `project`, `configuration`, `platform` und die Package-Zustände. Mutationen liefern zusätzlich `operation` und `succeeded`;
`succeeded` gibt den tatsächlichen booleschen SDK-Rückgabewert wieder, auch bei einem fehlgeschlagenen Auftrag. Anschließend die zurückgegebenen Zustände beachten.

```json
{"project":"C:\\Projects\\Components\\DesignPackage.dpk"}
```

Dieses Argument kann beispielsweise an `package_is_installed`, nach einem erfolgreichen Build an `package_install` und später an `package_uninstall` gehen.
Eine echte Installation oder Deinstallation in der laufenden Benutzer-IDE gehört nicht zu den isolierten Tests; diese prüfen die produktive Implementierung
mit nativen OTA-Fixtures. Release-Builds prüfen zusätzlich die Anbindung an die tatsächlich installierte ToolsAPI.

## Optionen suchen und in der IDE öffnen

`options_search` findet technische Optionsnamen und Typen aus der öffentlichen ToolsAPI. Deutsche und englische Aliasnamen helfen beispielsweise,
mit „Ausgabepfad“ die Optionen `DCC_ExeOutput`, `DCC_DcuOutput`, `DCC_BplOutput` und `DCC_DcpOutput` zu finden. Die Suche liest keine Optionswerte
und öffnet kein Fenster. `scope` wählt `all` (Standard), `ide`, `project` oder `insight`; `query` mit 1 bis 256 Zeichen ist erforderlich, `project` optional,
`maximum_results` begrenzt die Antwort auf 1 bis 500 Einträge. Für Projekte gelten die bereits geöffneten SDK-Projekte.
Der IDE-Insight-Katalog enthält die aktuell verfügbaren gecachten Einträge; seine Vollständigkeit und Aktualität sind unbekannt.

`options_open` öffnet Projektoptionen (`scope: "project"`, Standard), IDE-Optionen (`"ide"`) oder die IDE-Insight-Suche (`"insight"`).
Für Projektoptionen muss das gewählte Projekt bereits aktiv sein; ein anderes geöffnetes Projekt zuvor mit `project_activate` aktivieren.
Die optionalen Parameter `area`, `page`, `control` und `option` wählen einen Bereich, eine Seite, ein Control oder eine Option.
`option` akzeptiert den tatsächlich gefundenen SDK-Namen oder den exakten Titel eines Options-Treffers aus IDE Insight;
dazu je nach Optionskategorie `scope: "project"` oder `"ide"` wählen.
Für eine ausdrücklich angeforderte Option bevorzugt DAI die IDE-eigene Navigation über `INTAIDEInsightItem.Execute`, wenn ein eindeutiger echter
Optionseintrag in einer IDE-/Projektoptionen-Kategorie gefunden wurde. Allgemeine Commands-, Datei- oder Build-Einträge werden dafür nicht ausgeführt.
Danach bzw. als Fallback verwendet DAI die SDK-Dialogaufrufe und sucht in den tatsächlich vorhandenen Standard-VCL-Controls: beschriftete Editfelder,
Baum-/Tabseiten und Zeilen eines `TValueListEditor` oder `TStringGrid`. Private Sondercontrols oder nicht zuordenbare Optionen können
`unsupported` melden. Die Rückgabe bestätigt den erreichten Zustand; eine beliebige Delphi-Optionsseite ist nicht allgemein garantiert.

Explizite `configuration` und `platform` ändern die wirkliche aktive SDK-Auswahl des Projekts. Eine konkrete vorhandene Konfiguration und Plattform
verwenden; `Base`, `all` und `active` sind hierfür keine Schreibziele. DAI schreibt dabei keine Optionswerte und speichert das Projekt nicht automatisch.
Für Insight setzt `query` den SDK-Suchfilter und fokussiert das Suchfeld. Die öffentliche SDK bietet keinen gefilterten Ergebnisindex zur Vorwahl;
Ein Insight-Aufruf nur mit `query` zeigt die Suche; die Ausführung einer Optionsnavigation setzt die ausdrückliche Auswahl über `option` voraus.

Die modale Öffnung läuft asynchron. `options_open` gibt eine `request_id` zurück; denselben Aufruf anschließend nur mit dieser ID ausführen,
um den Status zu lesen. Weitere Selektoren zusammen mit `request_id` werden abgewiesen. Die Zustände unterscheiden `queued`, `opened`,
`focused`, `unsupported`, `error`, `closed` und `cancelled`; `page_selected` und `option_focused` bestätigen die einzelnen Schritte.
Suche und Navigationsstatus sind frei lesbare Metadaten. Öffnen benötigt je nach Ziel globale IDE-Änderungsrechte oder Projektschreibrechte.

Vor der ersten asynchronen Navigation wird das eigene Package im Prozess gehalten, damit ein modaler SDK-Aufruf bei einer
reentranten Deinstallation nicht in entladenen Code zurückkehrt. Zum Austausch der geladenen BPL die IDE neu starten.

Beispiel: Mit `options_search` zunächst die Ausgabepfad-Option finden:

```json
{"scope":"project","query":"Ausgabepfad","maximum_results":20}
```

Danach mit `options_open` die Option anzeigen und bei Bedarf die aktive Auswahl auf Release/Win64 ändern:

```json
{"scope":"project","option":"DCC_ExeOutput","configuration":"Release","platform":"Win64"}
```

Den technischen Namen aus dem tatsächlichen Suchergebnis verwenden: Liefert die SDK beispielsweise `OutputDir` statt `DCC_ExeOutput`,
ist dieser Name als `option` zu übergeben. Die genannten DCC-Namen sind Beispiele für SDK-Kataloge, die sie anbieten.

Zum Lesen des späteren Status nur die tatsächlich zurückgegebene ID übergeben:

```json
{"request_id":"<zurückgegebene ID>"}
```

## Aktiver Editor-Kontext

`editor_context` bündelt Projektgruppe, aktives Projekt und die aktive Quelleditor-Ansicht mit einsbasierter Cursorzeile und Editorspalte.
`include_open_files: true` fügt die geladenen IDE-Dateien hinzu. `include_selection: true` fragt separat den ausgewählten Text samt Positionen ab,
auch im Standardmodus `position`.

| `mode` | Inhalt |
| --- | --- |
| `position` | Cursorposition, ohne Quelltext zu lesen, sofern keine Auswahl angefordert ist. |
| `lines` | Die Cursorzeile oder die von der Auswahl berührten Zeilen, mit `lines_before` und `lines_after` (je Standard 5, höchstens 200). |
| `enclosing` | Vollständige umgebende Delphi-Methode oder Typdeklaration mit relativer Cursorposition, soweit eindeutig erkannt. |
| `adjacent_blocks` | Vollständige Pascal-Nachbarblöcke beiderseits der Auswahl bzw. des Cursors, mit `blocks_before` und `blocks_after` (je Standard 1, höchstens 10). |

```json
{"mode":"lines","lines_before":3,"lines_after":5,"include_selection":true,"include_open_files":true}
```

Der Text kommt aus dem aktuellen Editorpuffer und enthält ungespeicherte Änderungen. Für Text gilt dieselbe Leseprüfung wie bei `file_read`.
Bei einem Editorwechsel während der Freigabe gibt DAI keinen Text aus. Bei fehlender oder nicht unterstützter Auswahl, unklaren Blockgrenzen
oder einem zu kleinen Textlimit die Statusfelder in der Antwort prüfen. `maximum_characters` begrenzt Auswahl und Kontext zusammen
(Standard 16000, höchstens 65536). DAI gibt einen zu großen Block nicht als vollständigen Block aus. Der Debugzustand bleibt in `debugger_status`.
Editor-Cursorspalten sind visuell. Spalten in Auswahl und Blöcken zählen UTF-16-Codeeinheiten, jeweils ab 1. Auswahl- und Blockenden sind exklusiv.

## Code Insight und Delphi-LSP

DAI greift nicht als zweiter JSON-RPC-Client auf die privaten Standard-I/O-Pipes der von Delphi gestarteten `DelphiLSP.exe` zu. Stattdessen verwendet es den
bereits von der IDE verwalteten Provider über `IOTACodeInsightServices` und `IOTAAsyncCodeInsightManager`. Dadurch gelten dieselbe Projektkonfiguration,
dieselben Suchpfade und der von Delphi synchronisierte aktuelle Editorstand.

Die Integration ist ausschließlich lesend:

- `code_insight_status` listet Provider, Bereitschaft und unterstützte Operationen auf.
- `code_definition` ermittelt die Definition eines Symbols. `line` ist einsbasiert, `character` ist der nullbasierte Zeichenindex vor Tabulator-Expansion.
- `code_hover` liefert das IDE-Help-Insight. `line` und `column` sind einsbasierte Editorpositionen; die Datei muss sichtbar in einem Code-Editor geöffnet sein.
- `file_diagnostics` liest Fehler, Warnungen und Hinweise über `IOTAModuleErrors`; die Datei muss von der IDE geladen sein.
  `diagnostics_api` nennt `IOTAModuleErrors.GetErrors`; `diagnostics_freshness` ist `unknown` bei vorhandener Schnittstelle, sonst `unavailable`.
  Die ToolsAPI liefert keine Diagnoseversion und keine Prüfung eines beliebigen übergebenen Texts. Eine leere Liste beweist daher keine abgeschlossene
  Prüfung des neuesten Editorpuffers; für eine verbindliche Syntax-/Semantikprüfung den aktuellen Projektstand kompilieren.
- `project_context` liefert aktive Konfiguration, Plattform, Framework, Ziel, Projektdateien und ausgewählte ausgewertete DCC-Optionen.

Projektoptionen können gezielt gelesen und geändert werden:

- `project_options_configurations` nennt Konfigurationen einschließlich SDK-Schlüssel, Plattform und Elternkonfiguration.
- `project_options_read` liefert lokale und effektive Werte, `has_local_value`, die Herkunft und explizite Werte der Vorfahren.
  Standard ist die aktive Konfiguration/Plattform; mit `names` einzelne Optionen wählen. Ohne Namen werden nur explizite
  Eigenschaften der Eltern- und Plattformscopes aufgelistet, kein vollständiger Katalog aller denkbaren Standardoptionen.
- `project_option_set` und `project_option_remove` verlangen ausdrücklich Konfiguration, Plattform und Optionsname.
  Für gemeinsame Einstellungen `configuration: "Base"`, `platform: ""` angeben; ansonsten einen gelisteten Konfigurationsschlüssel
  und die konkrete Plattform verwenden. `active` ist bei Änderungen gesperrt.
- `value: ""` setzt mit ausdrücklich `merge_mode: "replace"` einen eigenen Leerwert für die neun bekannten Delphi-Listenoptionen:
  `DCC_Define`, `DCC_UnitSearchPath`, `DCC_IncludePath`, `DCC_ResourcePath`, `DCC_ObjPath`, `DCC_Namespace`,
  `DCC_UnitAlias`, `DCC_UsePackage` und `DCC_LibraryPath`. Andere leere Werte werden vor Änderungen abgewiesen, weil der native
  Setter sie sonst löschen kann. `project_option_remove` löscht den Eintrag ausdrücklich über `IOTABuildConfiguration.Remove`,
  sodass wieder die Vererbung greift. `merge_mode` ist `preserve` (Standard), `merge` oder `replace` für Listenoptionen.
- Änderungen markieren das IDE-Projekt als geändert; `project_save` speichert gesondert. Andere geladene Projekte vorher
  mit `project_activate` aktivieren. Der Optionszugriff wechselt Projekte nicht automatisch.

Die Werte stammen unverändert aus den ToolsAPI-Gettern und können unausgewertete Makros enthalten; `local_value` ist kein roher XML-Text. Nicht zuordenbare Standardwerte werden
mit `origin: "default_or_unset"` und ohne erfundene Konfigurationsquelle ausgegeben. Optionsnamen stehen beispielsweise in
`DCCStrs.pas` und `CommonOptionStrs.pas` der jeweiligen ToolsAPI-Installation.

Die SDK-Parent-Kette enthält nicht zwingend alle Plattformvererbungen. `sources` listet deshalb explizite Elternwerte und Plattformkandidaten.
Bei mehreren konkurrierenden Plattformquellen wird `source_resolution: "unknown"` und `origin_configuration: null` zurückgegeben.
Gleiche Werte belegen keine eindeutige Quelle. `merge_mode_applied` nennt, ob das SDK den verlangten Merge-Modus tatsächlich übernommen hat.

### Projektressourcen

Die Werkzeuge arbeiten mit den Einträgen aus **Projekt → Ressourcen und Bilder**. Optional wählt `project` ein geladenes Projekt. Standard ist das aktive Projekt.

- `project_resources_list` liefert Quelldatei, Typ und Bezeichner. `source: "ide_project"` umfasst Änderungen im geladenen Projekt. Wenn nur Projekttext verfügbar ist,
  bezeichnet `editor_buffer` dessen Inhalt und `saved_dproj` den gespeicherten Stand.
- `project_resource_add` erwartet `file`, `resource_type` und `resource_id`. Relative Dateipfade werden vom Projektverzeichnis aus aufgelöst.
- `project_resource_update` wählt per `resource_type` und `resource_id` aus und setzt die angegebenen Felder `new_file`, `new_resource_type` und `new_resource_id`.
- `project_resource_remove` entfernt die gewählte Referenz aus dem Projekt. Typ und Bezeichner identifizieren die Ressource.
- Änderungen brauchen Projektlese- und Projektschreibrechte. `project_save` speichert das Projekt getrennt.
  Schreibzugriffe setzen das geprüfte native Ressourcenmodell der IDE voraus.

Für Zusatzsymbole einer EXE je eine `.ico` als `ICON` hinzufügen. Eine ID wie `SHORTCUT_TEST` folgt in der Explorer-Reihenfolge auf `MAINICON`.
Delphi baut die Dialogressourcen in die `.dres` ein. Nach dem Build lässt sich die EXE unter **Anderes Symbol** als Quelle für jede Verknüpfung auswählen.
[Delphi-Ressourcen](https://docwiki.embarcadero.com/RADStudio/Florence/en/Resources_and_Images) · [Icon-Reihenfolge in Explorer](https://devblogs.microsoft.com/oldnewthing/20250210-00/?p=110854)

IDE-weite Einstellungen sind über `IOTAServices.GetEnvironmentOptions` und `IOTAOptions.GetOptionNames/GetOptionValue/SetOptionValue`
zugänglich. Diese Schnittstelle bietet kein allgemeines Löschen, Zurücksetzen oder Ermitteln einer Vererbungsquelle.
`options_search` und `options_open` ergänzen die Suche nach Optionsnamen und die Navigation im IDE-Dialog. Lesen oder Schreiben IDE-weiter Variantenwerte
benötigt weiterhin einen eigenen Zugriff; die Navigation setzt solche Werte nicht.

Code-Insight-Anfragen werden serialisiert, mit einem Timeout versehen und bei Zeitüberschreitung über `AsyncOperationCanceled` abgebrochen. Ein für Help
Insight gesetzter `SetQueryContext` wird anschließend stets mit `nil, nil` zurückgesetzt.
Jede Anfrage besitzt einen eigenen Callback-Empfänger. Verspätete Antworten bleiben damit ihrer ursprünglichen Anfrage zugeordnet, auch wenn der Provider
IDs erneut verwendet. Bis zum Abschluss hält DAI höchstens 256 Empfänger; bei erreichtem Limit werden weitere Anfragen mit einer Erklärung abgewiesen.
Liefert der Provider lediglich den Marker `HTML`, melden `success` und `found` den Wert `false`; dieser Marker enthält keinen verwendbaren Symboltext.
Beim dauerhaften Package-Abschluss werden neue Code-Insight-Anfragen gesperrt. Ausstehende Empfänger halten ihren eigenen Broker bis zum
tatsächlichen Callback gültig; sie greifen danach nicht auf finalisierte globale Sperren zu. Der Callbackcode wird vor Übergabe an OTA
im Prozess gehalten. Nach Nutzung von Code Insight erfordert ein Package-Austausch bzw. erneutes Laden daher einen IDE-Neustart.
Manuelles Stoppen und Starten des MCP-Servers bleibt möglich. Permanente Abschlüsse entfernen ausschließlich eigene wartende Logcallbacks;
eine fehlgeschlagene Serverbereinigung gibt den noch benötigten Server nicht frei.

Die öffentliche OpenToolsAPI stellt keinen allgemeinen Zugriff auf alle LSP-Methoden bereit. Insbesondere „Find all references“, Workspace-/Document-Symbole,
Rename, Call Hierarchy, Type Hierarchy und Semantic Tokens sind in dieser Stufe nicht enthalten. Dafür wäre zusätzlich eine eigene, von DAI verwaltete
LSP-Instanz pro Projekt erforderlich.

Schreibgeschützt bleiben:

```text
%BDS%\source
%BDSCatalogRepository%
%BDSCatalogRepositoryAllUsers%
%PUBLIC%\Documents\Embarcadero\Studio\37.0\Samples
```

Auch Ordner aus der Liste **Zusätzliche schreibgeschützte Verzeichnisse** bleiben bei einer überlappenden Schreibfreigabe schreibgeschützt.

Für den persönlichen Projektordner verwendet DAI den absoluten, aufgelösten Wert von `BDSPROJECTSDIR`, sofern vorhanden.
Ansonsten bestimmt die Sprache der IDE den letzten Ordnernamen unter `%USERPROFILE%\Documents\Embarcadero\Studio`.

| Deutsch | Englisch | Französisch | Japanisch |
| --- | --- | --- | --- |
| `Projekte` | `Projects` | `Projets` | `プロジェクト` |

## Projektoperationen

DAI kann Projekte erstellen, öffnen, speichern, entladen und aus einer Projektgruppe entfernen. Units und Form-Units können erstellt, geöffnet, aktiviert,
geschlossen und aus einem Projekt entfernt werden.

`editor_tab_close` erwartet den Dateipfad in `file` und schließt den geöffneten Quelltext-Tab. Bei einer DPR oder DPK bleibt das Projekt geladen.
`file_close` entlädt das zugehörige Modul. Für eine Projektgruppendatei schließt es die gesamte Gruppe. Für ein Projekt entscheidet die zuletzt
gespeicherte Gruppenmitgliedschaft über den Umfang.

- Steht das Projekt in der gespeicherten Gruppe, schließt DAI die Gruppe als Ganzes.
  Bei einer mehrdeutigen oder unlesbaren gespeicherten Projektliste schließt DAI ebenfalls die Gruppe.
- Wurde das Projekt nur vorübergehend hinzugefügt, entfernt DAI es aus der geladenen Gruppe.
- Bei einer ungespeicherten Gruppe entfernt DAI das ausgewählte Projekt. Ein Einzelprojekt ohne Gruppe wird als Projekt entladen.

Delphi kann bei beiden Werkzeugen seine Speicherrückfragen anzeigen. `file_close` meldet den Umfang als `scope` (`module`, `project` oder
`project_group`) und mit `project_removed_from_group`, ob es ein Projekt aus der laufenden Gruppe entfernt hat.

`project_open` ergänzt DPR-, DPK- und DPROJ-Projekte standardmäßig in der aktuellen Projektgruppe; vorhandene Projekte bleiben geöffnet.
`project_create` erstellt ebenfalls in dieser Gruppe. Ein bisher einzeln geöffnetes Projekt bleibt beim Hinzufügen erhalten.
Mit `close_others:true` schließen beide Werkzeuge vorab die aktuelle Projektgruppe. Delphis native Speicherrückfragen bleiben wirksam;
wird das Schließen abgebrochen, wird auch kein Projekt geöffnet oder erstellt. GROUPPROJ/BDSGROUP/BPG ersetzt beim Öffnen grundsätzlich die Gruppe,
da Delphi nur eine Projektgruppe gleichzeitig laden kann.

Beispielargumente für `project_open`: `{"file":"S:\\Projekte\\Demo\\Demo.dproj"}` ergänzt die Gruppe;
`{"file":"S:\\Projekte\\Demo\\Demo.dproj","close_others":true}` schließt sie vorher.
Für `project_create` entsprechend: `{"name":"Demo","directory":"S:\\Projekte\\Demo","close_others":true}`.

`project_open` liefert nach der erforderlichen DAI-Freigabe sofort einen Auftrag mit `request_id`; `opened: null` bedeutet, dass das Ergebnis noch nicht feststeht.
Den Status mit demselben Werkzeug und ausschließlich `{"request_id":"<Kennung aus der Antwort>"}` abfragen, in demselben KI-Chat bzw. derselben MCP-Sitzung.
`status` ist `queued`, `running`, `completed`, `cancelled` oder `error`; `phase` zeigt während der Arbeit `starting`, `closing`, `opening` oder `verifying`.
`finished` kennzeichnet das Ende; anschließend enthält `opened` das Öffnungsergebnis oder `error` den Fehler. Bis zu 64 Aufträge bleiben im aktuellen DAI-Lauf verfügbar.
Ein Client-Timeout bricht den IDE-Auftrag nicht ab. Einen laufenden Wechsel abfragen, statt ihn erneut zu starten; parallele andere Wechsel werden abgewiesen.
Delphis Speichern-, Verwerfen- und Abbrechen-Dialoge bleiben erhalten. Während einer Rückfrage bleibt der Auftrag offen. Status und der native Fallback
von `ide_windows_list` benötigen keine Antwort des IDE-Hauptthreads. Die Phase `closing` allein beweist noch keinen Speicherdialog.
`ide_dialog_inspect` kann bei weiterhin reagierender IDE einen modalen VCL-Dialog samt Buttons erkennen; native Windows-Dialoge zeigt die Fensterliste.
Statusabfragen setzen die Aktivitätsanzeige nicht auf „KI arbeitet“.

Ein einzeln angezeigtes Projekt besitzt normalerweise eine implizite Projektgruppe und bleibt beim Anhängen geöffnet. Für ein tatsächlich ungebundenes
Projekt ohne Gruppe bietet die öffentliche ToolsAPI keine sichere Übernahme; DAI bricht das Anhängen dann ab und lässt dieses Projekt geöffnet.
Ein ausdrückliches `close_others:true` erlaubt stattdessen das vorherige Schließen. Ein abgebrochener Schließvorgang kann bereits einzelne Module geschlossen
haben; das neue Ziel wird danach nicht mehr geöffnet oder erstellt. Das Entfernen über `project_remove` verlangt weiterhin eine zusätzliche DAI-Rückfrage.

## Kompilieren und Ausführen

Verfügbare Werkzeuge:

- `project_compile`
- `project_group_compile`
- `project_run`
- `project_stop`
- `msbuild_execute`
- `dcc32_execute`

### Einmalfreigabe für Build-Parameter

Beim Setzen oder Entfernen von „Optional Parameters“ (`DCC_AdditionalSwitches`) und Build-Ereignissen fragt DAI in der IDE nach.
Diese Entscheidung gilt nur für die Änderung. Auch bei dauerhafter Kompiliererlaubnis prüft DAI vor jedem über MCP angeforderten
Make oder Build die wirksamen Werte der aktiven Konfiguration und Plattform, einschließlich geerbter und zusammengeführter Optionen.
Das gilt auch für bereits vorhandene Projektdateien und Änderungen außerhalb von DAI.

- `project_compile` prüft das Projekt und seine von der IDE gemeldeten Abhängigkeiten. `project_group_compile` prüft die ganze Gruppe vor dem ersten Build.
- `project_run` prüft vor dem expliziten Build und vor dem Debuggerstart. Auch mit `build_first=false` kann die IDE beim Debuggerstart kompilieren und benötigt dafür die Kompilierberechtigung.
- Für `DCC_AdditionalSwitches` genügen bei den einzelnen Schaltern `-B`, `-Q`, `-H+`, `-H-`, `-W+` und `-W-` sowie Kombinationen daraus die normalen Kompilierrechte.
  Weitere Schalter, Pfade, Makros und Antwortdateien erfordern eine Einmalfreigabe. Das gilt auch für nicht leere `BCC_AdditionalOptions`,
  `ILINK_AdditionalOptions`, `TASM_AdditionalSwitches`, `PreBuildEvent`, `PreLinkEvent` und `PostBuildEvent`.
- Die Freigabe gilt pro Auftrag für die angezeigten Werte und das jeweilige Build-Ziel. DAI liest die Optionen unmittelbar vor dem Build erneut.
  Erscheinen dabei neue freigabepflichtige Werte, bricht DAI den Vorgang ab.
- Die Prüfung verwendet die von der ToolsAPI gemeldeten Optionen. Der Dialog zeigt Makros und Verweise auf Antwortdateien im Wortlaut.
  Die Auswertung zusätzlicher MSBuild-Importe, Makros und Dateiinhalte erfolgt durch das jeweilige Build-Werkzeug.

Bei `msbuild_execute` und `dcc32_execute` bestätigt der Benutzer jeden Aufruf einzeln mit EXE, Arbeitsverzeichnis und Argumentliste.
Der Dialog bietet „Einmal erlauben“ und „Ablehnen“ an.

`msbuild_execute` startet ausschließlich eine bekannte oder explizit angegebene `MSBuild.exe`. Ein expliziter Pfad muss unter `%BDS%`, `%WINDIR%`,
`%ProgramFiles%` oder `%ProgramFiles(x86)%` liegen. `dcc32_execute` verwendet ausschließlich `%BDS%\bin\dcc32.exe`.

Beide Compiler werden direkt mit `CreateProcess` gestartet. Es gibt keine Shell-Interpretation der Argumente. Standardausgabe und Standardfehler werden
begrenzt erfasst und als MCP-Ergebnis zurückgegeben. Die Ausgabe verwendet standardmäßig die Windows-OEM-Codepage; UTF-8-/UTF-16-BOMs werden erkannt.
Bei abweichend konfigurierten Werkzeugen kann `output_codepage` explizit gesetzt werden, etwa `65001` für UTF-8 oder `1252` für Windows-Western.
`0` wählt Windows-OEM. Das Ergebnis nennt unter `output_codepage` die tatsächlich verwendete Codepage; Compiler-Quelltextcodepage und Ausgabecodepage sind unabhängig.

## MCP-Werkzeuge

### Lesen

- `debugger_stacktrace`: Stack des angehaltenen Threads, standardmäßig maximal 50 Frames; optional eine OS-Thread-ID auswählen.
- `debugger_threads_list`: Threads eines ausgewählten oder aller Debuggerprozesse; `debugger_status` listet die Prozesse einschließlich gedebuggter Subprozesse.
- `ide_logs_read`: Compiler-/Debuggerlog mit Anzahl-, Index- und Zeichenlimit.

- `ide_status`
- `open_files_list`
- `editor_context`
- `projects_list`
- `package_is_installed`
- `project_files_list`
- `project_directory_files_list`
- `directory_files_list`
- `reference_roots_list`
- `reference_files_list`
- `file_read`
- `reference_file_read`
- `code_insight_status`
- `code_definition`
- `code_hover`
- `file_diagnostics`
- `project_context`
- `project_activate`
- `project_options_configurations`
- `project_resources_list`
- `project_options_read`
- `options_search`
- `project_option_set`
- `project_option_remove`
- `codex_registration_status`
- `clients_registration_status`
- `form_designer_inspect`
- `form_components_search`
- `form_component_properties`
- `form_palette_list`
- `ide_images_list`
- `debugger_status`
- `ui_window_inspect`
- `debugger_processes_list`
- `debugger_cursor_expression`
- `debugger_evaluation_status`
- `breakpoints_list`

### Bearbeiten und IDE-Steuerung

- `ide_window_control`: IDE-Fenster steuern; normaler Schließauftrag bewahrt Speicherrückfragen.

- `file_write`
- `file_edit`
- `project_create`
- `project_open`
- `project_save`
- `project_resource_add`
- `project_resource_update`
- `project_resource_remove`
- `project_remove`
- `package_install`
- `package_uninstall`
- `options_open`: Dialog öffnen und navigieren; mit ausschließlich `request_id` den Zustand lesend abfragen.
- `debugger_expression_ui`: Native Watch-/Auswerten-/Inspektoraktion; mit ausschließlich `request_id` den Zustand lesend abfragen.
- `unit_create`
- `form_unit_create`
- `file_open` und `file_activate`: Datei im Editor zeigen oder bei Bedarf öffnen. Optional setzen `line` und `column` den Cursor im aktuellen Puffer.
  Beide zählen ab 1. `column` ist die visuelle Editorspalte und setzt `line` voraus. Ohne `column` springt Delphi an den Zeilenanfang.
- `editor_tab_close` schließt einen geöffneten Quelltext-Tab.
- `file_close` entlädt eine Datei, ein Projekt oder eine Projektgruppe.
- `project_file_remove`
- `form_show_as_text`
- `form_show_designer`
- `form_components_select`
- `form_component_set_property`
- `form_component_move`
- `form_component_create`
- `form_component_delete`
- `breakpoint_set`
- `breakpoint_remove`
- `ui_message_box`
- `ui_input_box`
- `ui_balloon_hint`
- `ui_send_keys`
- `ui_control_click`
- `codex_register`
- `codex_unregister`
- `clients_register`
- `clients_unregister`

### Build und Laufzeit

- `project_compile`
- `project_group_compile`
- `project_run`
- `project_stop`
- `msbuild_execute`
- `dcc32_execute`
- `debugger_control`
- `debugger_process_load`
- `debugger_process_attach`
- `debugger_evaluate`
- `debugger_modify`

## KI-Client-Registrierung

Das Feld **DAI** rechts neben den Clientfeldern zeigt den Betriebsstatus. Grün steht für verbunden, Gelb für eine zu prüfende Verbindung, Rot für einen Laufzeitfehler und Grau für inaktiv. Der Tooltip nennt den Grund.

Die Optionsseite zeigt über der Ergebnisliste zehn kompakte Clientfelder: **Co**, **CC**, **CD**, **Ei**, **GC**, **GD**, **He**, **LM**, **OC**, **M**.
Die Kürzel stehen für Codex, Claude Code, Claude Desktop, Eigent, Gemini CLI, Gemini Desktop, Hermes, LM Studio, OpenClaw und manuelle Registrierung.
Dunkelgrau bedeutet nicht erkannt, Hellgrau inaktiv/nicht registriert, Rot notwendige Aktualisierung oder Fehler, Gelb einen Prüfhinweis,
Grün eine vorhandene aktuelle Registrierung und Blau eine manuelle Bestätigung. Maus-Hints nennen Client und Status; ein Klick oder Enter/Leertaste
wählt die Clientdetails aus. Die übrigen Statusfelder bleiben sichtbar. **M** fokussiert die allgemeine manuelle Bestätigung.
Eine Clientauswahl und die kopierbare Ergebnisliste zeigen weiterhin Status, Pfad, Hinweise und Sicherungsdateien. Alle Registrierungsoperationen sind Delphi-Code.
`clients_registration_status`, `clients_register` und `clients_unregister` nehmen optional `client` entgegen. Ohne Angabe bzw. mit `all` werden alle bekannten Clients geprüft;
bei der Registrierung werden nur erkannte Clients eingerichtet. Mit einer konkreten Client-ID ist eine ausdrückliche Einrichtung auch ohne vorhandene Konfigurationsdatei möglich.

| Client-ID | Client | Standardkonfiguration / Anschluss |
| --- | --- | --- |
| `codex` | Codex App / CLI / IDE | `%USERPROFILE%\.codex\config.toml`; native `DAI.McpBridge.exe --stdio` |
| `claude-code` | Claude Code CLI / VS Code | `%USERPROFILE%\.claude.json`; `mcpServers.dai`, `type: http` |
| `claude-desktop` | Claude Desktop | `%APPDATA%\Claude\claude_desktop_config.json`; native `DAI.McpBridge.exe` über stdio |
| `gemini` | Gemini CLI / Code Assist | `%USERPROFILE%\.gemini\settings.json`; `mcpServers.dai`, `httpUrl` |
| `hermes` | Hermes Agent / Desktop | `%LOCALAPPDATA%\hermes\config.yaml`; `mcp_servers.dai`, HTTP |
| `lm-studio` | LM Studio | `%USERPROFILE%\.lmstudio\mcp.json`; `mcpServers.dai`, HTTP |
| `openclaw` | OpenClaw | `%USERPROFILE%\.openclaw\openclaw.json`; `mcp.servers.dai`, `streamable-http` |
| `eigent` | Eigent | Einrichtung über die MCP-Oberfläche; kein belegtes automatisch beschreibbares Dateischema |
| `gemini-desktop` | Gemini Desktop / Consumer | Kein belegter allgemeiner lokaler MCP-Konfigurationsweg; verständlicher Hinweis statt Konfigurationsdatei |

Eigent kann den lokalen DAI-HTTP-Endpunkt mit `Authorization: Bearer <Token>` verwenden, soweit die installierte Version HTTP unterstützt. Bei stdio-Einrichtung:
`DAI.McpBridge.exe --stdio`. Für HTTP den aktuellen Port und Token aus den DAI-Optionen übernehmen.

Pfadüberschreibungen werden berücksichtigt: `CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `GEMINI_CLI_HOME`, `HERMES_HOME`, `OPENCLAW_CONFIG_PATH` und `OPENCLAW_STATE_DIR`.
`GEMINI_CLI_HOME` bezeichnet den Elternordner von `.gemini`. Mehrdeutige Hermes-/OpenClaw-Profile und schreibgeschützte OpenClaw-Konfigurationen werden mit Hinweis ausgelassen.

Vor vorhandenen Änderungen wird eine Sicherung angelegt. JSON-, JSON5- und unterstützte YAML-Konfigurationen werden gezielt ergänzt; andere Einstellungen bleiben erhalten.
Unmarkierte DAI-Einträge und nachträglich geänderte verwaltete Einträge gelten als Konflikt. Ein Eigent-Pfad wird nicht aus dem Firefox-Vorbild übernommen, ohne dessen Schema zu belegen.
Neue Dateien und Sicherungen mit Token erhalten private Windows-Dateirechte. Der Status enthält keine Tokenwerte.

Zum Austausch einer laufenden Bridge die betroffenen Bridge-Prozesse zuerst beenden.
Die automatische Einrichtung verwendet die Delphi-Brücke neben dem Package. Bei einem Versionswechsel beide Projekte für dieselbe IDE-Plattform bauen.
`Build.ps1` und die Projektgruppe `Projects/DAIProjectGroup.groupproj` enthalten beide Projekte.
DAI liest die eingebettete Versionskennung der Bridge ohne Programmstart. Bei einer erkennbaren älteren oder neueren Kennung zeigt es beide Versionen an.
Nach dem Austausch die Registrierung prüfen und bei Bedarf aktualisieren. Laufende STDIO-Clients übernehmen die neue EXE beim nächsten Verbindungsstart.
Die Prüfung einer bestehenden Registrierung akzeptiert eine Bridge mit passender STDIO-Broker-Version auch aus einem anderen Verzeichnis.
Ein gemeinsamer Starthelfer kann ein anderes gültiges Delphi-Profil adressieren. Der frühere `--url`-Modus verwendet `DAI_MCP_TOKEN`.
Nach Änderungen von Port, Token oder Registrierung die betroffenen MCP-Verbindungen neu laden bzw. den KI-Client neu starten.

Dokumentation: [Codex](https://developers.openai.com/codex/mcp/), [Claude Code](https://code.claude.com/docs/en/mcp),
[Claude Desktop](https://modelcontextprotocol.io/docs/develop/connect-local-servers), [Gemini CLI](https://geminicli.com/docs/tools/mcp-server/),
[LM Studio](https://lmstudio.ai/docs/app/mcp), [Hermes](https://hermes-agent.nousresearch.com/docs/reference/mcp-config-reference),
[OpenClaw](https://docs.openclaw.ai/gateway/config-extensions), [Eigent](https://www.eigent.ai/blog/eigent-how-to-setting-up-your-first-custom-mcp-server).

### Manuelle Registrierung

In den DAI-Optionen zeigt **Manuell registrieren…** die Angaben für den ausgewählten KI-Client:
HTTP-URL mit Authorization-Header, Programm/Argumente/Umgebung für die STDIO-Brücke und den optionalen Starthelfer.
Für unterstützte Clients enthält der Dialog zusätzlich den Konfigurationspfad und ein Beispiel im jeweiligen Format.
Bei „Alle erkannten Clients“ oder einem nicht automatisch unterstützten Client gibt es allgemeine Verbindungsdaten und ein STDIO-Beispiel.
**Angaben kopieren** übernimmt den Dialoginhalt einschließlich Token in die Zwischenablage. Beim Öffnen wird nichts gespeichert oder registriert.
Die Beispiele verwenden die aktuellen Eingaben für Port und Token sowie die ausgewählte Verbindungsebene; geänderte Werte zuerst in DAI speichern.

Mit **Manuell registriert** wird ausschließlich „Nicht registriert“ im DAI-Button unterdrückt.
Diese Bestätigung prüft keine Verbindung und erklärt keine automatisch gefundenen Einträge für gültig.
Hinweise auf veraltete Registrierungen, Konflikte, Lesefehler und Serverfehler bleiben sichtbar.
Die Checkbox wird mit **Speichern** oder **Registrieren** übernommen; **Abbrechen** verwirft die Änderung.
Gemeinsame Verbindungen speichern sie unter `HKCU\Software\DelphiAI\DAI\Connection`, IDE-eigene Verbindungen im jeweiligen DAI-Profil,
jeweils als `ManualClientRegistration` (standardmäßig aus). Die gemeinsame Bestätigung gilt dadurch auch für andere Delphi-Versionen.

**Eigent manuell eingerichtet** und **Gemini Desktop manuell eingerichtet** bestätigen diese beiden Clients einzeln. Ihre Felder sind zunächst hellgrau
und nach der Bestätigung blau. Das allgemeine **Manuell registriert** bestätigt keinen bestimmten Client. Diese Angaben sind keine automatische
Erkennung oder Verbindungsprüfung. Sie bleiben bis **Speichern** oder **Registrieren** Entwürfe; auch getrennte Entwürfe der Verbindungsebenen bleiben erhalten.
Die bestätigten Client-IDs werden unter denselben Registrybereichen als `ManualClientRegistrations` gespeichert (etwa `eigent;gemini-desktop`).
Der MCP-Status behält für diese Clients `supported: false` und `status: manual_configuration`; `registered: true` kennzeichnet ihre bewusste Bestätigung.

### Codex und vorhandener Skill

Die Optionsseite zeigt den Status folgender Dateien über `FileExists` und die DAI-Verwaltungsmarker an:

```text
%USERPROFILE%\.codex\config.toml
%USERPROFILE%\.agents\skills\dai-delphi-ide\SKILL.md
```

Ohne `CODEX_HOME` verwendet DAI ausdrücklich `%USERPROFILE%`. `TPath.GetHomePath` zeigt unter Windows auf `%APPDATA%` und ist für diese benutzerspezifischen Codex-Pfade ungeeignet.
Beim nächsten Registrieren entfernt DAI ausschließlich eigene markierte Altinhalte unter `%APPDATA%`.

Der persönliche Skill liegt unter `.agents\skills`; ein Verzeichnis `.skills` wird von DAI nicht verwendet. Der Skill enthält Arbeitsanweisungen. Der primäre Codex-Eintrag startet die Bridge über STDIO. Der Starthelfer behält die HTTP-Verbindungsdaten für den alten HTTP-Endpunkt als Ausweichweg.

„Registrieren“ ergänzt ausschließlich einen markierten DAI-Block und den verwalteten Skill. „Deregistrieren“ entfernt nur diese verwalteten Inhalte.

Der verwaltete Skill heißt `dai-delphi-ide`, einschließlich seines Verzeichnis- und YAML-Namens. `SKILL.md` bleibt der vorgeschriebene Einstiegsdateiname.
Registrieren migriert eigene ältere `delphi-ide\SKILL.md`-Dateien unter `%USERPROFILE%` und `%APPDATA%` nach erfolgreichem Schreiben des neuen Skills.
Status und Deregistrierung erkennen beide alten Pfade. `MigrateSkillFiles` führt nur diese Skillmigration durch, ohne Einstellungen oder Clientkonfigurationen zu schreiben.
Fremde Inhalte werden anhand fehlender DAI-Marker erhalten; ein fremdes neues Ziel führt vor Änderung der Clientkonfiguration zum Konflikt.
Eigene Verwaltungsdateien heißen `<Clientkonfiguration>.dai-registration.json`; Sicherungen/temporäre Dateien enthalten `.dai-<GUID>.bak` bzw. `.tmp`.
Vorgeschriebene gemeinsame Clientdateinamen wie `config.toml`, `settings.json`, `mcp.json` und `config.yaml` behalten ihren Namen.
Ein bereits vorhandener, nicht markierter `[mcp_servers.dai]`-Abschnitt wird nicht überschrieben.

Der erzeugte `SKILL.md` enthält gültige YAML-Metadaten (`name`, `description`), aktuelle Werkzeugnamen, Parameter, Hashkonfliktbehandlung und Zugriffsgrenzen.
Der Skill nennt DAI ausdrücklich als Werkzeug für Delphi und die Delphi-IDE. Vor Änderungen an Delphi-Quelltexten (einschließlich INC),
SQL-Skripten, Formularen sowie Projekt- und Projektgruppendateien muss der KI-Client immer die DAI-Erreichbarkeit und den geladenen IDE-Zustand prüfen.
Andere Dateitypen wie CMD, PS1 oder TXT sind bei Delphi-Projektbezug oder bekanntem IDE-Puffer einbezogen. Vor Skriptläufen gelten dieselben
Prüfungen für deren mögliche Schreibziele; externe Skripte dürfen den Pufferschutz nicht umgehen. Reine Windows-, Dateisystem- oder
Skriptdiagnosen ohne solche Schreibaktionen benötigen keine vorsorgliche DAI-Abfrage. Ungespeicherte Benutzeränderungen dürfen nicht
ungefragt gespeichert, verworfen oder überschrieben werden. Diese Kernhinweise liefert DAI auch über `instructions` bei `initialize`
und `server/discover` an andere Clients.
Neue Registrierungen erhalten den aktuellen Skill; einen bereits von DAI verwalteten Skill aktualisiert erneutes `Registrieren`.

Ein vorhandener fremder `dai-delphi-ide`-Skill wird nicht überschrieben. Die automatische Skill-Erkennung ist hier für Codex eingerichtet; andere Clients benötigen ihre eigene Skill-Installation.

## Formdesigner und Debugger

`form_designer_inspect(file)` liest Komponenten, Auswahl und skalare veröffentlichte Eigenschaften aus einem geladenen Formularmodul.
`form_show_designer(file)` öffnet das Formular bei Bedarf und zeigt dessen Designer.
Die Komponentenwerkzeuge arbeiten mit diesem geladenen Designer; `file` bezeichnet dessen PAS-, DFM- oder FMX-Datei.

DFM-/FMX-Änderungen möglichst mit den nativen Designerwerkzeugen ausführen: Komponenten anlegen/löschen, Properties ändern sowie Position,
Größe und Parent anpassen. Für unterstützte Operationen diese Werkzeuge bevorzugen; Computer Use nur bei fehlendem passendem DAI-Werkzeug.
Formulartext nur für dort nicht unterstützte Änderungen und ausschließlich im IDE-Puffer bearbeiten. `form_show_as_text` schaltet normalerweise den
vorhandenen Editor-Tab der PAS-Unit auf Formulartext um; PAS und DFM erscheinen standardmäßig nicht in getrennten Tabs. Nach dem Wechsel die
gewünschte DFM-/FMX-Datei über ihren vollständigen Pfad erneut lesen und den tatsächlichen Inhalt prüfen. Ungespeicherte PAS-Änderungen
nicht ungefragt speichern oder verwerfen, um den Ansichtswechsel zu ermöglichen.

Ereignisse wie `OnClick` zuerst mit `form_component_properties` prüfen. `display_value` enthält den zugewiesenen Methodennamen.
Zum Zuweisen im Designer den Methodennamen als String `value` an `form_component_set_property` übergeben. Bei einem freien Ereignis kann
der Delphi-Standardeditor Deklaration und Rumpf erzeugen. Bei einem belegten Ereignis kann ein neuer Name den bisherigen Handler umbenennen.
Danach den aktuellen PAS-Puffer erneut lesen und den Rumpf ergänzen. Bei direkter Textbearbeitung erst Deklaration und Implementierung mit
passender Signatur in PAS anlegen und danach die Zuweisung in DFM/FMX eintragen.

| Werkzeug | Funktion / Parameter |
| --- | --- |
| `form_components_search` | Namen mit `query` durchsuchen, optional `use_regex` und `case_sensitive`; `class_name` und `parent` filtern zusätzlich. `maximum_results`: 100, höchstens 4096. |
| `form_components_select` | Benannte `components` über ToolsAPI selektieren; `add_to_selection` erweitert die Auswahl, `focus` ist standardmäßig `true`. |
| `form_component_properties` | Properties von `component` lesen. Optional `properties` als Namensliste, auch verschachtelte Pfade wie `Font.Size`. |
| `form_component_set_property` | `component`, `property` und skalaren JSON-`value` über den offiziellen Designer-Propertyeditor setzen, einschließlich `Name`. |
| `form_component_move` | Position mit `x`/`y`, Größe mit `width`/`height` und optional Parent ändern. Nicht angegebene Werte bleiben erhalten. |
| `form_component_create` | Registrierte `class_name` über `IOTAFormEditor.CreateComponent` einfügen; optional `name`, Parent, Position/Größe und `select` (Standard `true`). |
| `form_component_delete` | Benannte `component` mit dem nativen Designer samt Unterkomponenten löschen. Root, geerbte und eingebettete Unterkomponenten sind geschützt; speichert nicht. |
| `form_palette_list` | Komponenten und Kategorien der IDE-Palette auslesen; `query`, `category`, `include_unavailable` und `maximum_results` (500, höchstens 4096). |
| `ide_images_list` | PNGs aus der Komponentenpalette (`source: "palette"`) oder der IDE-Aktionsliste (`source: "actions"`) lesen. |

`query` sucht unabhängig von der Groß-/Kleinschreibung nach einem Teil des qualifizierten Namens oder des Anzeigetitels, etwa `FMX.StdCtrls.TButton`.
`maximum_results` begrenzt die Antwort auf 1 bis 32 Bilder (Standard 10). Die Antwort enthält PNG-Daten als `png_base64` sowie `mime_type`, `width` und `height`.
Die Komponentensuche umfasst auch momentan nicht verfügbare Einträge, sofern sie im aktuellen Palettenbaum vorhanden sind.

Beim Einfügen und Parentwechsel wählt `parent` einen expliziten Container. `parent_mode` erlaubt `explicit`, `selected`, `selected_parent` oder `root`.
Einfügen verwendet standardmäßig `selected`: Kann die ausgewählte Komponente keine Controls aufnehmen, wird ihr geeigneter Parent verwendet;
ohne Auswahl wird der Formularcontainer verwendet. `selected_parent` fügt neben der ausgewählten Komponente ein.
Beim Verschieben bleibt der bisherige Parent ohne `parent` oder abweichenden `parent_mode` erhalten.
Die Eignung des Containers wird geprüft; nichtvisuelle Komponenten haben keinen visuellen Parent.
Die Create-Koordinaten sind Ganzzahlen; `-1` überlässt den jeweiligen Wert dem Designer. Beim Move können FMX-Koordinaten Dezimalzahlen sein.

```json
{"file":"MainForm.pas","query":"^Button[0-9]+$","use_regex":true}
```

```json
{"file":"MainForm.pas","component":"Button1","property":"Name","value":"SaveButton"}
```

```json
{"file":"MainForm.pas","class_name":"TButton","name":"SaveButton","parent":"Panel1","x":16,"y":16}
```

Eigenschaftsänderungen und Umbenennungen verwenden die IDE-Propertyeditoren, Auswahl und Erzeugen die öffentliche ToolsAPI.
Löschen ersetzt die Auswahl durch die benannte Komponente und verwendet die native Designer-Löschaktion; andere zuvor ausgewählte Komponenten
werden nicht mitgelöscht. Die IDE verwaltet Unterkomponenten, Referenzen und Quelltextanpassungen. Anschließend wird das Entfernen erneut geprüft.
Eine einzelne gemeinsame Undo-Transaktion wird für Designeroperationen nicht zugesichert.
Bei Umbenennungen und beim Erzeugen wird der tatsächliche Komponentenname zurückgelesen. `source_declaration_verified: false` kennzeichnet,
dass DAI die Pascal-Felddeklaration nicht unabhängig verifiziert; insbesondere wird bei selbst umbenennenden Komponenten keine Synchronisierung aus `ValidateRename` abgeleitet.
Der Parentwechsel kann über die native Komponente erfolgen und meldet die Änderung dem Designer.
Die Werkzeuge speichern weder Formular noch PAS-Unit automatisch. Ergebnisse melden den tatsächlichen Designerzustand;
eine gemeinsame Undo-Transaktion für mehrere Änderungen wird nicht garantiert. Lesen benötigt Projektrechte oder die Referenzfreigabe, Auswahl und Änderungen zusätzlich Projektschreibrechte.
Mutationen sind auf Workspace-Dateien beschränkt; schreibgeschützte Referenzformulare bleiben unverändert.
DFM-/FMX-Inhalte können auch den ungespeicherten Zustand liefern (`source: designer_buffer`). Für direkte Formtextänderungen weiterhin den IDE-Textpuffer verwenden.

`debugger_status` liefert Prozess-/Threadzustände; `breakpoints_list` die Quellhaltepunkte.
`debugger_threads_list` liest standardmäßig den aktuellen Debuggerprozess; `process_id` wählt eine gelistete Windows-Prozess-ID,
`all_processes: true` alle von Delphi gedebuggten Prozesse einschließlich gedebuggter Subprozesse. `maximum_threads` begrenzt die gesamte
Antwort auf standardmäßig 200 Threads, höchstens 5000; Gesamtzahlen und `truncated` bleiben sichtbar.
`debugger_stacktrace` verwendet den angehaltenen aktuellen Thread oder optional `process_id` und `thread_id` aus diesen Listen.
`maximum_frames` begrenzt auf standardmäßig 50 Frames (höchstens 500), `maximum_characters` auf standardmäßig 20.000 Zeichen.
Die Frame-Indizes beginnen bei 1. Fehlender beziehungsweise noch nicht zugänglicher Stack wird erklärt; `retryable` erlaubt erneutes Lesen.
Beide Werkzeuge verändern weder die aktuelle Prozess-/Threadauswahl noch die Ausführung. Per-Frame-Modul und -Adresse bleiben `null`,
weil die verwendeten öffentlichen ToolsAPI-Getter diese Angaben nicht liefern.
`breakpoint_set` erwartet `file`, eine einsbasierte `line`, optional `enabled` (Standard `true`), `condition` und `pass_count` (Standard `0`).
`breakpoint_remove(file, line)` entfernt passende Quellhaltepunkte. Änderungen sind auf Workspace-Dateien beschränkt.
`debugger_control(action)` unterstützt `pause`, `continue`, `step_into`, `step_over`, `step_out` und `detach` mit Prüfung des aktuellen Prozesszustands.
Starten/Beenden erfolgt über `project_run` und `project_stop`. Ein bereits laufender Debugger wird durch `project_run` nicht unbeabsichtigt neu gestartet.
Haltepunkte, Debugger-Steuerung, Status und Debugger-Auflistungen verwenden die Ausführungs-/Debuggerberechtigung.

### Lokale Anwendungsfenster, Tastenkürzel und Buttons

`debugger_windows_list` liefert Fenster und Controls. `ide_dialog_inspect`, `ide_dialog_click` und
`ide_dialog_close` arbeiten mit VCL-Dialogen innerhalb der Delphi-IDE. Für Fenster der laufenden Anwendung
und anderer lokaler Windows-Prozesse stehen `ui_window_inspect`, `ui_send_keys` und `ui_control_click` bereit.
Alle drei verwenden die globale Ausführungsfreigabe und benötigen kein aktives Delphi-Projekt.

`ui_window_inspect(window_handle, maximum_controls, timeout_ms)` bestätigt das konkrete lokale Fenster,
seinen Prozess und die sichtbaren Controlmetadaten. Es liefert einen kurzlebigen `snapshot_token` und die
Controlhandles. Eingabefeldtexte und DAI-Freigabedialoge werden ausgelassen. Der Snapshot bindet nachfolgende
Aktionen an den beobachteten Prozess und Fensterstand; bei Veränderungen erneut erfassen.

`ui_send_keys` erwartet `target` und ein `keys`-Array für einen Tastendruck beziehungsweise ein Tastenkürzel.
Bei `target: "window"` ist der Snapshot erforderlich. DAI aktiviert dieses Fenster und prüft den tatsächlichen
Vordergrund unmittelbar vor der Eingabe. `target: "system"` wählt ausdrücklich die globale Windows-Eingabe und
verwendet keinen Snapshot. Die aktuell gedrückten Modifikatortasten werden berücksichtigt.

Nach dem Erfassen des Anwendungsfensters lässt sich beispielsweise das Logfenster mit diesem Tastenkürzel öffnen:

```json
{"target":"window","snapshot_token":"<Token aus ui_window_inspect>","keys":["CTRL","SHIFT","ALT","L"]}
```

Für eine einzelne Taste besteht `keys` etwa aus `["ENTER"]` oder `["F5"]`. Jeder Aufruf beschreibt einen
Tastendruck; mehrere Aufrufe bilden eine Folge. Eingefügte Events und gegebenenfalls erforderliches Loslassen
werden getrennt gemeldet. `handled: null` bedeutet, dass die Verarbeitung durch die Anwendung noch zu prüfen ist.
Externe Fokuswechsel und Windows-Eingabebeschränkungen können die Zustellung beeinflussen.

`ui_control_click(snapshot_token, control_handle)` prüft einen zuvor erfassten aktivierten nativen Button und
reiht `BM_CLICK` asynchron in die Windows-Nachrichtenwarteschlange ein, etwa für „Neu laden“ im Logfenster.
`queued` bestätigt das Einreihen; danach mit Fenster-/Debuggerstatus oder der fachlichen Anzeige prüfen, was die Anwendung
verarbeitet hat. Controlklassen ohne unterstützte Buttonsemantik erhalten einen erklärten Fehler. Für IDE-eigene VCL-Dialogbuttons
die vorhandenen `ide_dialog_*`-Werkzeuge verwenden; deren Beschriftungen werden im neuen lokalen Snapshot ausgelassen.

Diese Werkzeuge bedienen das lokale Windows-System. Fenster auf einem Remote-Debuggerrechner benötigen eine
Steuerungsmöglichkeit auf diesem Rechner. Eine vom Debugger gemeldete Prozess-ID allein belegt keinen lokalen Prozess.
[Windows-Tastatureingabe](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-sendinput),
[Buttonnachricht](https://learn.microsoft.com/en-us/windows/win32/controls/bm-click).

### Externe Prozesse und Remote-Debugging

`debugger_processes_list(remote_host, maximum_processes)` listet die vom aktuellen IDE-Debugger gemeldeten
Prozesse auf. Ohne `remote_host` wird lokal abgefragt. Die Antwort zeigt Gesamtzahl, Grenze und `truncated`.
Bei einer leeren Antwort bleibt `enumeration_confirmed` unbekannt, da die SDK-Aufrufe bei fehlender
Debugger-Unterstützung auch ohne Fehlermeldung zurückkehren können.

`debugger_process_load(executable, arguments, remote_host)` übergibt einen ausführbaren Dateipfad und Startparameter.
Remote-Pfade beziehen sich auf den Zielrechner. `debugger_process_attach(process_id, remote_host,
pause_after_attach, detach_on_reset)` verwendet eine Prozess-ID aus der Liste desselben Rechners.
Beide Attach-Optionen sind standardmäßig `true`. Ein aktiver Debuggerprozess muss vor einem neuen Start oder Attach beendet
oder getrennt werden. `action_invoked` bestätigt den SDK-Aufruf; `process_observed` zeigt einen bereits zugeordneten Prozess.
Status, Thread-/Stack- und Ausdruckswerkzeuge verwenden die Debuggerverbindung zum Zielprozess.
`debugger_windows_list` liest Fenster auf dem lokalen Windows-Rechner.
Den weiteren Zustand mit `debugger_status` prüfen. Mit `debugger_control(action: "detach")` lässt sich die
Debuggerverbindung lösen. `project_stop(debugger: true)` beendet den aktuellen Debuggerprozess.

Diese Aufrufe verwenden den aktuell ausgewählten IDE-Debugger. Für die Debuggerauswahl, PAServer-Profilwahl,
das Arbeitsverzeichnis und die vollständigen gespeicherten Werte von „Prozess laden“ und „Mit Prozess verbinden“
ist weiterhin der native IDE-Dialog erforderlich. `debugger_status` weist die verfügbaren Prozessfunktionen aus.
Die öffentliche ToolsAPI bietet hier `CreateProcess`, `AttachProcess` und `EnumerateRunningProcesses`.
[Prozess laden, lokal](https://docwiki.embarcadero.com/RADStudio/Florence/en/Load_Process_Local),
[Prozess laden, remote](https://docwiki.embarcadero.com/RADStudio/Florence/en/Load_Process_Remote),
[Mit Prozess verbinden](https://docwiki.embarcadero.com/RADStudio/Florence/en/Attach_to_Process).

### Geplante Geräte-, SDK- und Bereitstellungswerkzeuge

Die nächste Erweiterung sollte die von der IDE angebotenen Zielplattformen, Projektzuordnung, SDK-Versionen,
PAServer-Profile und Zielgeräte zunächst lesend sichtbar machen. Auswahl und Konfigurationsänderungen brauchen
jeweils eigene Aktionen. Die von der IDE gelieferten Gerätenamen sind als IDE-bekannte Ziele zu kennzeichnen;
eine tatsächliche Verbindung muss gesondert geprüft werden. Designer-Geräteprofile beschreiben die Formularvorschau.

Bereitstellungseinträge sollten mit Build-Konfiguration, Plattform, lokalem und entferntem Pfad sowie Aktivierung
aufgelistet und gezielt bearbeitet werden können. Kompilieren, Bereitstellen und Starten brauchen getrennte
Ergebniszustände. Dafür sind `IOTAProjectPlatforms`, `IOTAPlatformSDKServices`, `IOTARemoteProfileServices`,
`IOTAExternalDeviceServices` und `IProjectDeployment` die vorhandenen Einstiegspunkte.

Für Android ist die lokale SDK-/Geräteverbindung zu berücksichtigen. iOS und macOS bringen die Mac-/PAServer-Verbindung
sowie je nach Ziel Signierung und Provisionierung hinzu. VCL/FMX, Zielplattform und SDK-Frameworkpfade sind
getrennte Angaben. Für DAI sind diese Funktionen geplant.
[iOS-Entwicklung](https://docwiki.embarcadero.com/RADStudio/Florence/en/IOS_Mobile_Application_Development),
[Provisionierung](https://docwiki.embarcadero.com/RADStudio/Florence/en/Provisioning_Page).

### Ausdrücke auswerten und Werte ändern

`debugger_evaluate` wertet einen Delphi-Ausdruck im angehaltenen Debuggerthread aus, zum Beispiel:

```json
{"expression":"Self.Tag"}
```

`process_id` und `thread_id` wählen OS-IDs aus den Prozess-/Threadlisten. Ohne Angabe wird der aktuelle angehaltene Thread gewählt;
DAI bindet dieses Ziel vor Berechtigungsdialogen. `source_file` und `line` müssen gemeinsam angegeben werden und setzen den lexikalischen
Quellkontext der Auswertung. Damit wird kein Stackframe ausgewählt. Die unterstützte Ausdruckssprache bestimmt der Delphi-Debugger;
komplette Pascal-Anweisungsblöcke lassen sich damit nicht beliebig ausführen.

`side_effects` ist standardmäßig `"none"`. `"properties"` erlaubt Property-Auswertung, `"all"` die vom Debugger unterstützten Seiteneffekte
einschließlich Funktionsaufrufen. Beide verlangen zusätzlich Ausführungsrechte. `format_specifiers` übergibt bis zu 256 druckbare ASCII-Zeichen
an das SDK. `maximum_characters` begrenzt den Ergebnistext auf standardmäßig 4096, höchstens 65536 Zeichen; `truncated` zeigt die Begrenzung.

`debugger_cursor_expression` liest zunächst die sichtbare einzeilige Auswahl, andernfalls einen einfachen Delphi-Zugriff am Cursor,
etwa `Self.Tag`, `Obj.Field`, `Ptr^.Field` oder `Items[Index]`. Automatische Erkennung führt keine Funktionen aus und ignoriert Kommentare,
Strings und komplexe Ausdrücke. Solche Ausdrücke ausdrücklich markieren oder als `expression` angeben. Mehrzeilige und rechteckige Auswahlen
werden abgewiesen. `line`/`column` sind einsbasiert; `expression_start`/`expression_end` sind UTF-8-Bytepositionen ab 0, Ende exklusiv.
`source_sha256` bezeichnet den tatsächlich gelesenen Editorpuffer. Der Reader ist auf 16 MiB, eine Zeile auf 65536 Zeichen begrenzt.

`debugger_evaluate` und `debugger_modify` können diesen Ausdruck mit `{"use_cursor":true}` übernehmen; bei Modify zusätzlich `value` angeben.
`use_cursor` darf nicht mit `expression`, `source_file` oder `line` kombiniert werden. DAI prüft den aktiven Quelleditor und die Leseberechtigung
seines Projekts vor dem Lesen. Designer oder eine veraltete TopView liefern keinen vermeintlichen Cursorausdruck.

Zum Zuweisen eines neuen Werts:

```json
{"expression":"Self.Tag","value":"1"}
```

Diese Argumente gehören zu `debugger_modify`. `value` ist ein Delphi-Wertausdruck; für eine Stringkonstante beispielsweise `"'Hallo'"`.
DAI wertet den Zielausdruck unmittelbar vor Modify ohne Seiteneffekte aus und prüft `can_modify`. Eine erfolgreiche synchrone Vorprüfung
und die Zuweisung laufen im selben IDE-Thread ohne dazwischenliegende Dialoge oder Nachrichtenverarbeitung. Reentranz, Zielwechsel oder
eine verzögerte Vorprüfung verhindern die Zuweisung. Modify verlangt Ausführungsrechte und ändert den Debuggee, keine Quelldatei.
Debuggerwerte, Wertzuweisungen und Ergebnisabfragen verwenden ausdrücklich den globalen Berechtigungskontext; das aktive Projekt oder eine
lexikalische Quelldatei beweisen keine Zugehörigkeit eines Debug-Prozesses. Bei `use_cursor` kommt die Leseberechtigung des tatsächlichen
Dateiprojekts hinzu. Alle nativen Ausdrucksaktionen benötigen ebenfalls globale Debuggerrechte zusätzlich zum Zugriff auf den Editor;
eine hinzugefügte Überwachung kann der Debugger sofort oder später automatisch auswerten.

Antworten enthalten `request_id`, `status`, `sdk_result`, `result_text` und bekannte SDK-Ergebnisdaten; unbekannte Werte bleiben `null`.
Bei `deferred` den Zustand mit `debugger_evaluation_status({"request_id":"..."})` abholen. `busy`/`retryable` erlauben einen erneuten Versuch.
`timeout_ms` liegt zwischen 100 und 30000 ms, Standard 5000. Ein Timeout beendet nur das Warten: Eine gestartete Funktion oder Zuweisung
kann weiterlaufen. `sdk_pending` meldet den weiterhin offenen SDK-Vorgang; derselbe Thread bleibt bis zum Callback oder seiner Zerstörung belegt.
Maximal 32 SDK-Vorgänge und 64 abgeschlossene Ergebnisse werden gehalten. Die Statusabfrage verarbeitet einmal anstehende Debuggerereignisse.
Bei Modify beschreibt `modify_attempted`, ob der Zuweisungsaufruf gestartet wurde; `modified` bleibt bei offenem Aufruf `null`.
Späte Callbacks ergänzen das tatsächliche SDK-Ergebnis und `modified`, auch wenn `status` weiterhin `timed_out` oder `cancelled` lautet.
`registration_uncertain` meldet eine ungewisse SDK-Notifierregistrierung; `receiver_retained` zeigt die weiterhin gebundene Receiverkapazität.
Eine verzögerte Vorprüfung startet nach ihrem Callback niemals automatisch Modify; die Änderung muss erneut ausdrücklich angefordert werden.

### Überwachungen und native Debuggerdialoge

`debugger_expression_ui` ruft die öffentlichen Editorbefehle der Delphi-IDE auf:

| `action` | IDE-Befehl |
| --- | --- |
| `add_watch` | Überwachten Ausdruck hinzufügen |
| `watch_at_cursor` | Ausdruck am Cursor anzeigen / in Überwachungen übernehmen |
| `evaluate_modify` | Auswerten/Ändern öffnen |
| `inspect_at_cursor` | Debug-Inspektor am Cursor öffnen |

Der Aufruf benötigt Quelldatei-Leserechte und globale Ausführungsrechte. Er verändert weder Cursor noch Auswahl und läuft asynchron:
`{"request_id":"..."}` fragt beim selben Werkzeug nur den Status ab. `queued`, `invoking`, `invoked`, `error` und `cancelled` beschreiben den Aufruf;
`action_invoked` bestätigt die Rückkehr des nativen Befehls. Daraus lässt sich weder ein hinzugefügter Watch noch ein geschlossener Dialog ableiten.
Auswerten/Ändern und Inspektor benötigen einen angehaltenen Debuggerthread. Native Dialoge bleiben durch den Benutzer bedienbar.

Die öffentliche ToolsAPI besitzt keine Schnittstelle zum Auflisten, Bearbeiten oder Löschen der IDE-Watchliste.
Diese Funktionen sind daher nicht verfügbar; `debugger_status.expression_capabilities` nennt die unterstützten SDK-Funktionen und diese Grenzen.
Einzelne bekannte Watch-Ausdrücke lassen sich mit `debugger_evaluate` auswerten. Der Debug-Inspektor ist ein nativer Dialog, keine strukturierte
Objektbaum-Abfrage. DAI hält das Package ab dem ersten Debugger-Notifier oder eingereihten Editorbefehl geladen; für einen BPL-Austausch die IDE neu starten.

## Build

PowerShell:

```powershell
.\BuildHelper\Build.ps1 -Configuration Release -Platform Both
```

Mit dem Verzeichnis der registrierten BDS-Standardinstallation:

```powershell
.\BuildHelper\Build.ps1 `
  -Configuration Release `
  -Platform Win32 `
  -BdsRoot 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
```

Erwartete Ausgaben mit Delphi 13 / BDS 37.0:

```text
Build\_Win32\DAI370.bpl
Build\_Win32\DAI.McpBridge.exe
Build\Win32\DAI.dcp
Build\_Win64\DAI370.bpl
Build\_Win64\DAI.McpBridge.exe
Build\Win64\DAI.dcp
```

EXE und BPL liegen unabhängig von Debug/Release in `Build\_Win32` beziehungsweise `Build\_Win64`. Die DCPs bleiben in `Build\Win32` und `Build\Win64`.
Ein Konfigurationswechsel ersetzt die Ausgabe derselben Plattform. DCUs bleiben unter `Build\<Plattform>-<Konfiguration>-Dcu` getrennt;
die Bridge verwendet `Build\<Plattform>-<Konfiguration>-BridgeDcu`. Die DPROJ-Dateien legen diese Ausgaben und den SDK-Suchpfad
für Builds aus der IDE und über den CompileHelper fest.
Auch Testausgaben verwenden flache Namen wie `Build\Tests-CodeInsight-Win64` und `Build\Tests-CodeInsight-Win64-Dcu`.
Alle Ausgabeverzeichnisse liegen direkt unter `Build`; Testdaten mit eigenen Unterverzeichnissen liegen im temporären Verzeichnis.

Win32 und Win64 sind im DPROJ aktiviert. Mit `-Platform Win32` oder `-Platform Win64` kann auch nur eine Architektur gebaut werden.
`-Platform IDE` baut nur die Architekturen der installierten IDEs. Dazu werden die Registrywerte `App` und `App x64` sowie die Existenz der jeweiligen
`bds.exe` geprüft. Ein vorhandener Win64-Compiler allein bedeutet keine installierte 64-Bit-IDE.
`DllSuffix=$(Auto)` im DPROJ und `{$LIBSUFFIX AUTO}` im DPK verwenden automatisch das Package-Versionssuffix des Compilers.
Die Ausgabeverzeichnisse bleiben gleich; BPLs verschiedener Delphi-Versionen erhalten unterschiedliche Namen. DCP-/DCU-Dateien bleiben ohne Versionssuffix.
DCP und Bridge derselben Plattform werden jeweils durch den letzten Build ersetzt, auch bei einem Wechsel der Delphi-Version.
Das DAI-Package verwendet die Delphi-Ausgabe ohne C++Builder-Header und -Bibliotheken.
`Build.ps1` prüft die beim aktuellen Build neu geschriebene versionierte BPL sowie die Bridge auf PE-Signatur, Zielarchitektur und DLL-/EXE-Typ.
Eine vorhandene alte `DAI.bpl` oder eine unveränderte BPL eines früheren Builds zählt dabei nicht als erfolgreiches Build-Ergebnis.

`Build.ps1` baut Package und Bridge über `BuildHelper/DelphiCompileHelper.exe`. Die [Helper-ReadMe](BuildHelper/DelphiCompileHelper-ReadMe.md)
beschreibt Aufrufe, Package-Registrierung, Quelle und Austausch der EXEs.

Die Projektgruppe für den IDE-Build liegt unter [`Projects/DAIProjectGroup.groupproj`](Projects/DAIProjectGroup.groupproj).

### Laufende IDE und Bridge

Beim externen Build verwaltet der mitgelieferte `DelphiCompileHelper.exe` gesperrte BPLs und EXEs. Er räumt alte Sicherungen
auf und benennt die gesperrte Ausgabe vor dem Kompilieren um. Ist etwa `DAI370.bpl.deleted` noch belegt, verwendet er
`DAI370.bpl.deleted2`, `DAI370.bpl.deleted3` usw. Für die Bridge gilt dasselbe Schema ab `DAI.McpBridge.exe.deleted`.

Bleibt der ursprüngliche Pfad nach einem Fehler frei, stellt der Helper die in diesem Durchlauf umbenannte Datei wieder her.
Blockiert Windows die Wiederherstellung, meldet der Helper beide Pfade und den Windows-Fehler. `Build.ps1` übernimmt den Fehler
ohne zweiten Compilerlauf. Nach Erfolg prüft das Skript für Package und Bridge jeweils, ob die erwartete Datei neu geschrieben wurde und
ob ihr Binärformat zur gewählten Architektur passt. Erst danach kommt die Registrierung infrage.

Beim direkten Bridge-Build in Delphi verschiebt das Pre-Build-Ereignis nur die gesperrte EXE der Zielplattform nach demselben Namensschema.
Das Ereignis beendet keine Bridge-Prozesse. Dieses IDE-Ereignis läuft vor dem Compiler. Scheitert der direkte IDE-Build, kann die bisherige
EXE noch unter dem Sicherungsnamen liegen. Beim nächsten Start lädt Delphi die neue BPL, und neue Bridge-Prozesse verwenden die neue EXE.

Mit `-DelphiVersion 11`, `12` oder `13` wird die passende Installation anhand ihrer BDS-Registryversion gesucht:

| Delphi | BDS-Registryversion | AUTO-Suffix / Package |
| --- | --- | --- |
| 11 Alexandria | `22.0` | `280` / `DAI280.bpl` |
| 12 Athens | `23.0` | `290` / `DAI290.bpl` |
| 13 Florence | `37.0` | `370` / `DAI370.bpl` |

`DelphiCompileHelper -IsInstalled` prüft je Version `:x86` und `:x64` im Standardprofil `BDS`. Exitcode 4 überspringt eine fehlende
IDE-Architektur. Ein verfügbarer Win64-Compiler allein genügt zum Bauen mit `-Platform Both`, für die Registrierung zählt die installierte IDE.
`-DelphiVersion` ignoriert ein geerbtes `%BDS%`. Für den Einzelbuild mit `-BdsRoot` prüft das Skript zusätzlich den registrierten Installationspfad.
`-SkipMissing` überspringt eine fehlende Version, wenn kein explizites Installationsverzeichnis angegeben wurde.

## Installation in der 32- und 64-Bit-IDE

Ein fertiges GitHub-Release entpacken und [`Register-DAI.cmd`](docs/Release-Installation.md) öffnen. Die Batch übergibt die enthaltenen BPLs an
`DelphiRegisterHelper.exe`. Im Dialog wählst du Delphi-Version, IDE-Architektur und Profil pro Package. Die ZIP enthält auch die Helper-ReadMe.

### Release-ZIP und GitHub

Für eine ZIP mit allen installierten IDE-Versionen `Build+Register.cmd` öffnen und **B** wählen.
Nach einem erfolgreichen Release-Build erzeugt `Build.ps1` automatisch `dist/DAI-<Version>.zip`.
Die Version stammt aus `CDAIVersion`. Das Archiv enthält die in diesem Lauf gebauten IDE-Packages und je eine Bridge pro Architektur
in `Win32` und `Win64`. Delphi 11 bietet nur eine Win32-IDE.

Auch **A**, **N** und direkte Release-Einzelbuilds ersetzen die ZIP derselben Version nach erfolgreichem Abschluss.
Bei **N** enthält sie daher nur die neueste installierte Delphi-Version. Debug-Builds, **R**, übersprungene Einzelbuilds
und fehlgeschlagene Durchläufe lassen ein vorhandenes Archiv unverändert.

`RELEASE.cmd` schlägt die aktuelle DAI-Version vor und verwendet genau die ZIP dieser Version.
Es liest die enthaltenen Delphi-Versionen und IDE-Architekturen aus dem Archiv und ergänzt den Release-Text,
auch bei einer eigenen Vorlage. Vor der Bestätigung zeigt es den fertigen Text an. Eine beispielhafte Ergänzung lautet

> Packages für Delphi 11 (Win32), Delphi 13 (Win32, Win64).

Für eine manuelle Auswahl aus bereits gebauten Dateien steht weiterhin das Archivskript zur Verfügung.
Mit `-Force` ersetzt es eine vorhandene ZIP.

```powershell
.\BuildHelper\New-DAIReleaseArchive.ps1 -Version 1.2.45 -Target 11-Win32,13-Win32,13-Win64
```

Das Beispiel übernimmt die Binaries aus `Build/_Win32` und `Build/_Win64`. Für den Upload mit `RELEASE.cmd` lässt sich GitHub CLI bei Bedarf
über [`Install-GitHub-CLI.cmd`](Install-GitHub-CLI.cmd) installieren. Die Batch verwendet Chocolatey (`gh`), wenn es verfügbar ist,
ansonsten WinGet (`GitHub.cli`). Eine vorhandene Installation wird weiterverwendet.

Das Design-Time-Package muss zur Architektur der **IDE** passen. Die Zielplattform eines geöffneten Anwendungsprojekts ist dafür nicht maßgeblich.

| IDE | Programm relativ zu `%BDS%` | Package relativ zum DAI-Projekt | Package-Schlüssel unter dem BDS-Benutzerprofil |
| --- | --- | --- | --- |
| 32 Bit | `bin\bds.exe` | `Build\_Win32\DAI370.bpl` | `Known Packages` |
| 64 Bit | `bin64\bds.exe` | `Build\_Win64\DAI370.bpl` | `Known Packages x64` |

Bei der vorliegenden Installation lauten die Schlüssel:

```text
HKEY_CURRENT_USER\Software\Embarcadero\BDS\37.0\Known Packages
HKEY_CURRENT_USER\Software\Embarcadero\BDS\37.0\Known Packages x64
```

Die Tabelle zeigt Delphi 13; andere Compiler erzeugen ihr eigenes AUTO-Suffix.
In der jeweiligen IDE über `Component → Install Packages → Add` das passende BPL auswählen. Eine zuvor installierte unsuffigierte `DAI.bpl` dabei ersetzen,
damit DAI nicht doppelt geladen wird. Die native Bridge aus demselben Buildverzeichnis neben dem BPL belassen.
Die Package-Zuordnung erfolgt über die verschiedenen Schlüsselnamen; ein Wechsel der Registry-View allein ersetzt sie nicht.

Alternativ kann `Build.ps1` das Package nach einem erfolgreichen Build für den aktuellen Windowsbenutzer registrieren:

```powershell
.\BuildHelper\Build.ps1 -Configuration Release -Platform IDE -DelphiVersion 13 -Register
```

`-Register` aktiviert die optionale Registrierung. `DelphiCompileHelper.exe` registriert die neu erzeugte und geprüfte BPL im BDS-Standardprofil des aktuellen Benutzers
für die passende Delphi-Version und IDE-Architektur. Er wird erst nach allen angeforderten Package- und Bridge-Builds aufgerufen.
Alte DAI-Einträge aus früheren Ausgabeordnern dieses Checkouts werden migriert. Für den Wechsel von einer anderen DAI-Installation
auf diesen Checkout lässt sich der Eintrag über `Register-DAI.cmd` gezielt aktualisieren.
Andere Packages bleiben erhalten. Es werden keine HKLM-Schlüssel geschrieben und keine Administratorrechte benötigt.
Die betreffende IDE vor Build und Registrierung schließen und anschließend wieder öffnen, damit sie das Package lädt und keine alten Registrierungen
beim Beenden zurückschreibt. Eine fehlende 64-Bit-IDE wird bei `-Platform IDE` übersprungen.

### Build- und Registrierungsmenü

`Build+Register.cmd` startet `BuildHelper\Build.ps1 -Menu`. Die Auswahl erfolgt mit einer Taste. Der Helper baut jeweils Package und Bridge
für die tatsächlich installierten IDE-Architekturen von Delphi 11 bis 13 im Profil `BDS`.

| Taste | Aktion | Registrierung |
| --- | --- | --- |
| **B** | Alle installierten Versionen bauen | Keine |
| **A** | Alle installierten Versionen bauen und registrieren | Automatisch im Standardprofil `BDS` |
| **N** | Nur die neueste installierte Version bauen und registrieren | Automatisch im Standardprofil `BDS` |
| **R** | Vorhandene DAI-Packages in `DelphiRegisterHelper.exe` öffnen | Versionen, Architekturen und weitere Profile im Dialog auswählen |

Bei **B** und **A** baut DAI in aufsteigender Reihenfolge, sodass die neueste Version zuletzt die gemeinsame Bridge schreibt.
Nach einem Fehler läuft die nächste Version weiter. **N** sucht von oben und meldet einen Fehler beim jüngsten installierten Delphi direkt.
Die automatische Registrierung erfolgt pro Delphi-Version erst, wenn alle gewählten Plattformen für Package und Bridge erfolgreich geprüft wurden.
**R** übergibt die vorhandenen versionierten Packages aus `Build\_Win32` und `Build\_Win64`. Der Dialog übernimmt Änderungen erst nach deiner Auswahl.

Für Skripte und CI funktionieren die gleichen Buchstaben ohne Menü. Der bisherige Aufruf mit `--no-pause` allein entspricht **A**.
Bei einem Fehler oder ohne passende IDE liefert der Menübuild Exitcode 1, bei Erfolg 0.

```bat
Build+Register.cmd -Action B --no-pause
Build+Register.cmd -Action A --no-pause
Build+Register.cmd -Action N --no-pause
Build+Register.cmd -Action R
```

```powershell
.\BuildHelper\Build.ps1 -Action B
.\BuildHelper\Build.ps1 -Action N
```

Beide vollständigen Package-Builds wurden mit Delphi 13 / BDS 37.0 geprüft. Der Nutzer bestätigte außerdem Build und Package-Installation unter Delphi 11.
Jedes Package muss mit der Toolchain und den ToolsAPI-Units seiner IDE-Version gebaut werden. Der Delphi-12-Build und die vollständigen Funktionstests
unter Delphi 11/12 stehen noch aus. Die globale Instanzsperre selbst ist versionsunabhängig.

Referenzen: [64-Bit-IDE](https://docwiki.embarcadero.com/RADStudio/Florence/en/64-bit_IDE),
[Package-Installation](https://docwiki.embarcadero.com/RADStudio/Florence/en/InstallIDEPackage),
[Compiler- und Package-Versionen](https://docwiki.embarcadero.com/RADStudio/Florence/en/Compiler_Versions_Table).

## Verbindungstest

```powershell
.\Test-MCP.ps1 -Port 7331 -Token '<Bearer-Token>'
.\Test-MCP.ps1 -Mode Modern -Port 7331 -Token '<Bearer-Token>'
```

Im Standardmodus führt das Skript `initialize`, `notifications/initialized`, `tools/list` und `tools/call → ide_status` aus.
Mit `-Mode Modern` verwendet es `server/discover` und die erforderlichen MCP-Metadaten und HTTP-Header. In der Delphi-IDE können Berechtigungsdialoge erscheinen.

Die isolierten Tests verwenden eigene Fixtures und IDE-/Settings-Stubs:

```powershell
.\Scripts\Test.BuildRegistration.ps1
.\Scripts\Test.BuildOutput.ps1
.\Scripts\Test-ClientRegistration.ps1 -Platform Win32
.\Scripts\Test-ClientRegistration.ps1 -Platform Win64
.\Scripts\Test.Protocol.ps1 -Platform Win32
.\Scripts\Test.Protocol.ps1 -Platform Win64
.\Scripts\Test.Sessions.ps1 -Platform Win32
.\Scripts\Test.Sessions.ps1 -Platform Win64
.\Scripts\Test.Instance.ps1 -Platform Both
.\Scripts\Test.ServerLifecycle.ps1 -Platform Both -Linkage Both -HostPeers
.\Scripts\Test.SourceView.ps1 -Platform Both
.\Scripts\Test.SourceSearch.ps1 -Platform Both
.\Scripts\Test.SearchService.ps1 -Platform Both
.\Scripts\Test.DirectorySearch.ps1 -Platform Both
.\Scripts\Test.SearchDispatch.ps1 -Platform Both
.\Scripts\Test.SourcePaths.ps1 -Platform Both -StrictSeparators
.\Scripts\Test.EditorWrite.ps1 -Platform Both
.\Scripts\Test.ProjectGroups.ps1 -Platform Both
.\Scripts\Test.PermissionRouting.ps1 -Platform Both
.\Scripts\Test.PermissionOptions.ps1 -Platform Win32
.\Scripts\Test.PermissionOptions.ps1 -Platform Win64
.\Scripts\Test.EditorChanges.ps1 -Platform Both
.\Scripts\Test.ProjectSummary.ps1 -Platform Both
.\Scripts\Test.PackageSummary.ps1 -Platform Both
.\Scripts\Test.Packages.ps1 -Platform Both
.\Scripts\Test.PackageDispatch.ps1 -Platform Both
.\Scripts\Test.Windows.ps1 -Platform Both
.\Scripts\Test.ReadOnlyPolicy.ps1
.\Scripts\Test.CodeInsight.ps1 -Platform Both
.\Scripts\Test.Designer.ps1 -Platform Both
.\Scripts\Test.Build.ps1 -Platform Both
.\Scripts\Test.Dialogs.ps1 -Platform Both
.\Scripts\Test.Log.ps1 -Platform Both
.\Scripts\Test.Runtime.ps1 -Platform Both
.\Scripts\Test.Options.ps1 -Platform Both
.\Scripts\Test.Toolbar.ps1 -Platform Both
.\Scripts\Test.Toolbar.ps1 -Platform Both -Focus Popup
.\Scripts\Test.IDEControl.ps1 -Platform Both
.\Scripts\Test.Messages.ps1 -Platform Both
.\Scripts\Test.Stack.ps1 -Platform Both
.\Scripts\Test.Threads.ps1 -Platform Both
.\Scripts\Test.CursorExpression.ps1 -Platform Both
.\Scripts\Test.Evaluation.ps1 -Platform Both
.\Scripts\Test.ExpressionUI.ps1 -Platform Both
.\Scripts\Test.ExpressionDispatch.ps1 -Platform Both
.\Scripts\Test.ToolDispatch.ps1 -Platform Both
python .\Scripts\test_bridge.py
```

Die Instanztests verwenden eigene zufällige Objektnamen und prüfen auch getrennte Win32-/Win64-Prozesse sowie Prozessabbruch.
Dabei werden keine tatsächlichen Client-Konfigurationen verändert und keine Designer-/Debuggeraktionen in der laufenden IDE ausgelöst.

Der native Dateiende-Test benötigt eine laufende Delphi-IDE mit DAI. Ohne `-Execute` führt er keine Aktion aus. Mit `-Execute` erzeugt er
ausschließlich temporäre Test-Units, ändert und speichert diese über DAI und prüft Editor- sowie Dateiinhalte einschließlich Schlussumbrüchen.
Er verändert keine Benutzerdateien oder Projektgruppen und startet oder beendet keine IDE. Gespeicherte Test-Tabs werden geschlossen;
Belegdateien bleiben im gemeldeten temporären Verzeichnis erhalten. DAI-Berechtigungen bleiben wirksam.

```powershell
.\Scripts\Test.EditorEof.ps1 -Execute
.\Scripts\Test.EditorEof.ps1 -Execute -DeferredSave
.\Scripts\Test.EditorEof.ps1 -Execute -Suite Stress
.\Scripts\Test.EditorEof.ps1 -Execute -Suite Stress -DeferredSave
```

Die Basisfälle prüfen null, einen und zwei Schlussumbrüche. Die Stressfälle prüfen große ANSI-/Unicode-Dateien, LF/CRLF und Änderungen
der letzten Quelltextzeile. `-DeferredSave` ändert mehrfach ungespeichert und speichert erst danach dieselbe Testdatei.

## Statische Prüfung

```powershell
python .\Scripts\verify.py
```

Geprüft werden unter anderem Dateinamen, Unit-Namen, DPK-/DPROJ-Referenzen, XML, erforderliche MCP-Werkzeuge, bekannte ungültige Delphi-Typen, fehlende DAI-Typdeklarationen, Altbezeichnungen, unqualifizierte `TMonitor`-Aufrufe, Tabulatoren, gemischte Zeilenenden und die maximale Zeilenlänge von 180 Zeichen.

Die Standardpaket-Abhängigkeit `xmlrtl` stellt den XML-Parser für die DPROJ-Formatversion in der Projektübersicht bereit.

## Hinweis zur Binärprüfung

Der überarbeitete Stand wurde mit der lokal installierten Delphi-13-Toolchain kompiliert. Die IDE-Integration von Designer, Debugger und Dialogen
muss zusätzlich im laufenden RAD Studio geprüft werden; Compiler- und isolierte Protokolltests ersetzen diesen Praxistest nicht.
