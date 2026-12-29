# Änderungsprotokoll

## 1.2.46

- DAI merkt sich zu jeder lokalen Berechtigungsbestätigung den Tag der letzten erfolgreichen Prüfung. Bestehende Bestätigungen erhalten das Datum bei der nächsten Nutzung.
- Die Tests verwenden eigene temporäre Schlüssel unter `HKCU\Software\DelphiAI` und hinterlassen nach erfolgreichem Abschluss keine leeren Testzweige.

## 1.2.45

- `Build.ps1` erstellt nach erfolgreichen Release-Builds eine ZIP mit den neu gebauten IDE-Packages und Bridges. `RELEASE.cmd` ergänzt die enthaltenen Delphi-Versionen und IDE-Architekturen im Release-Text.
- DAI prüft Projekt-, Gruppen- und globale Berechtigungen vor der Übernahme. Die IDE fragt bei fehlender oder geänderter Bestätigung nach und speichert die Freigabe mit Windows-DPAPI im Benutzerprofil.
- DAI prüft Aktionsnamen vor der Berechtigungsabfrage für Debugger und IDE-Fenster.

## 1.2.44

- DAI prüft optionale Compilerparameter und Build-Ereignisse beim Ändern und erneut vor dem Kompilieren oder Debuggerstart. Direkte MSBuild- und DCC32-Aufrufe erfordern jeweils eine Einmalfreigabe in der IDE.

- `Build+Register.cmd` startet das PowerShell-Menü für alle Builds, alle Builds mit BDS-Registrierung, die neueste installierte Delphi-Version oder die manuelle Profilauswahl.
- DelphiCompileHelper übernimmt beim externen Build gesperrte BPLs und EXEs inklusive nummerierter Sicherungen und Wiederherstellung bei fehlender Ausgabe. DAI prüft anschließend beide Build-Ergebnisse. Laufende Bridge-Prozesse bleiben aktiv.
- Die globale Option „Verzeichnisverknüpfungen folgen“ erlaubt bei Bedarf Junctions und symbolische Ordnerlinks für Dateien, Quellensuche und Index. Sie ist standardmäßig aus.

- Bei einer abweichenden Bridge zeigt die Registrierung die erkannte und die benötigte Version an, sofern die EXE eine lesbare DAI-Kennung enthält.
- Gespeicherte Projektgruppen haben gemeinsame Rechte. DAI merkt sich die erste Gruppe für einzeln geöffnete Projekte und fragt vor dem Ersetzen eigener Regeln nach.
- Die Optionen erlauben zusätzliche globale und projektspezifische Verzeichnisse sowie bis zu zwei übergeordnete Ebenen. Externe Einzelzugriffe und Projektwechsel können einmalig in der IDE bestätigt werden.
- Dateizugriffe und Verzeichnislisten prüfen Umleitungen auch ohne Inhaltsfilter.
- Die Dateiwerkzeuge schützen DAI-Berechtigungen und bekannte KI-Client-Konfigurationen auch beim Öffnen, Aktivieren und Bearbeiten im Editor.
- Neue Editor-Tabs über DAI sind auf Projektdateien und freigegebene Referenzen beschränkt. Schon geladene Quelldateien bleiben zugänglich.

## 1.2.43

- `editor_tab_close` schließt einzelne Editor-Tabs. `file_close` kann jetzt auch Projekte und Projektgruppen entladen.
- Der Codex-Skill und die MCP-Werkzeugbeschreibungen erklären die native Zuweisung von Ereignissen und die Reihenfolge PAS vor DFM/FMX bei Textbearbeitung.
- `ide_images_list` liest vorhandene Icons registrierter Palettenkomponenten und IDE-Aktionen anhand ihrer Namen als PNG.
- DAI prüft die Bridge-Version vor Änderungen an der Codex-Registrierung. Eine fehlende oder unpassende Bridge erhält eine eigene Meldung.
- Der Codex-Registrierungsstatus akzeptiert LF-Zeilenenden und zusätzliche Leerzeilen in vollständigen DAI-Blöcken.

## 1.2.42

- Die Vorabprüfung für IDE-Builds löst benutzerdefinierte Delphi-Umgebungsvariablen und Projektmakros wie `$(MainSource)` in den Ausgabepfaden auf. Unauflösbare Ausgabepfade werden weiterhin vor dem Build gemeldet.

## 1.2.41

- DAI und der Starthelfer liefern die Cache-Angaben für MCP 2026-07-28. Dadurch kann Codex ihre Werkzeuge wieder laden.
- Package und Bridge verwenden beim IDE- und Skript-Build die Ausgabe- und SDK-Suchpfade aus der jeweiligen DPROJ.
- Der DAI-Package-Build erzeugt nur die Delphi-Ausgaben und spart die C++Builder-Dateien `.bpi`, `.lib` und `.a` aus.

## 1.2.40

- EXE und BPL werden unter `Build/_Win32` und `Build/_Win64` ausgegeben. DCU- und DCP-Pfade behalten ihre bisherigen Namen.
- Delphi-Projektgruppe, Package und Bridge liegen unter `Projects/`. Die Build-Ausgaben bleiben unter `Build/`.
- Skripte und EXEs für Build und Release liegen unter `BuildHelper/`. Die DAI-Build-Skripte verwenden den mitgelieferten DelphiCompileHelper. Release-ZIPs öffnen den nativen DelphiRegisterHelper zur Auswahl der IDE-Architektur, Delphi-Version und des Profils.
- Vor dem IDE- und MSBuild-Build gibt die Bridge ihre Ziel-EXE frei. Dabei beendet sie laufende Instanzen dieser EXE in der aktuellen Windows-Sitzung und verhindert den Neustart der alten EXE während des Builds.

## 1.2.39

- Die Bridge zeigt mit `--help` die Hilfe und mit `--version` die Version.
- Die DAI-Optionen zeigen den IDE- und Brokerstatus neben den Clientregistrierungen.
- Die Registrierungsprüfung akzeptiert kompatible STDIO-Bridges aus anderen Verzeichnissen und gültige Starthelfer für andere IDE-Profile im gemeinsamen Bereich.
- Gleichwertige JSON-Einträge aus Delphi 11 und 13 gelten bei der Statusprüfung als aktuell. Beide erzeugen denselben Codex-Skill.

- Der HTTP-Endpunkt ist standardmäßig ausgeschaltet und lässt sich je Verbindungsbereich aktivieren. STDIO und die Named-Pipe-Anbindung sind portunabhängig.

- Die Bridge hostet HTTP unabhängig von Delphi und verbindet sich per Named Pipe mit den IDEs derselben Windows-Anmeldung. Codex und Claude Desktop verwenden STDIO.
  Weitere Clients können HTTP mit Bearer-Token verwenden.
- Der Broker speichert den letzten Werkzeugkatalog pro BDS-Pfad und Registry-Profil. `dai_instances_list`, `dai_target_tools` und das optionale Argument
  `ide` ermöglichen die Auswahl mehrerer Delphi-Instanzen und die Katalogabfrage bei geschlossener IDE.

## 1.2.38

- `editor_context` bündelt die aktive IDE-Ansicht, die Cursorposition und optional die Dateiliste, Auswahl, Kontextzeilen oder vollständige umgebende und benachbarte Pascal-Codeblöcke aus dem aktuellen Editorpuffer.
- Die Client-Registrierung wiederholt das Ersetzen einer kurzzeitig gesperrten Datei. Anhaltende Windows-Dateifehler nennen die betroffene Datei und Fehlernummer. Konflikte mit Codex-Markern und fremden Einträgen erhalten eine eigene Meldung.
- `ui_window_inspect`, `ui_send_keys` und `ui_control_click` erfassen lokale Anwendungsfenster, senden Tastenkürzel an ein bestätigtes Fenster oder ausdrücklich global und reihen native Buttonklicks asynchron ein.

## 1.2.37

- Die Optionen und der Tooltip des DAI-Buttons zeigen die DAI-Version. Im Kontextmenü ist „Server stoppen“ bei laufendem Server der Standardeintrag.

- Die Status-Memos haben einen sichtbaren Rahmen. Die Spaltenüberschriften der Berechtigungen stehen direkt über den Auswahlfeldern.

- Das Mausrad scrollt auch am freien Rand der DAI-Optionsseite. Über ComboBoxen bleibt es bei der Bedienung der Auswahl.

- Der Mausrad-Hook der Optionsseite wird auch bei direkter Frame-Zerstörung und nativer Zerstörung des Elternfensters freigegeben. Package-Abbau sperrt die erneute Installation vor allen wartenden Shutdown-Schritten und entfernt die Optionsseite frühzeitig. Damit bleiben keine Windows-Callbacks auf die entladene DAI-BPL zurück.

- Zehn farbige Client-Statusfelder über der Registrierungsanzeige zeigen den Zustand kompakt. Klick, Enter oder Leertaste wählen die Details; andere Clients bleiben in der Übersicht sichtbar. Erforderliche Updates/Fehler sind rot, kleinere Prüfhinweise gelb und vorhandene aktuelle Registrierungen grün; „unverändert“ ohne Registrierung bleibt inaktiv.
- Eigent und Gemini Desktop können je Verbindungsbereich einzeln als manuell eingerichtet bestätigt werden und erscheinen dann blau. Die allgemeine manuelle Bestätigung besitzt ihr eigenes M-Feld. Entwürfe werden erst beim Speichern oder Registrieren übernommen; bestehende automatische Warnungen bleiben wirksam.

## 1.2.36

- `debugger_processes_list`, `debugger_process_load` und `debugger_process_attach` erschließen die Prozessfunktionen des aktuellen IDE-Debuggers lokal und remote. `debugger_control` unterstützt zusätzlich `detach`; der Status beschreibt Fähigkeiten und Grenzen der öffentlichen ToolsAPI.

- ICO-Ressourcen werden unter ihrem tatsächlichen Dateinamen hinzugefügt. Dadurch entfällt die temporäre PNG-Referenz beim Hinzufügen von Symbolen.

- Der Mausrad-Hook der DAI-Optionen wird beim Freigeben des letzten Frames und vor dem Entladen des Packages abgemeldet.

- `project_resources_list`, `project_resource_add`, `project_resource_update` und `project_resource_remove` verwalten die Einträge aus „Ressourcen und Bilder“. `project_save` speichert die Änderungen.

- `file_open` und `file_activate` springen optional zu einer Quellzeile und öffnen die Unit bei Bedarf. Der DAI-Skill kombiniert den Sprung mit einem kurzen Codex-Dateilink.

- Die DAI-Optionen zeigen zuerst die Registrierung mit ihren Schaltflächen, danach Berechtigungen, Server und Verzeichnisse.
  Das Mausrad scrollt beim Zeigen auf die Seite auch mit Tastaturfokus im Optionsbaum.

- file_write und file_edit beachten für Pascal-Einrückungen die Option „Tabulatorzeichen verwenden“ und die Tabstopps der Zieldatei. Nur bei ausgeschalteter Option werden führende Code-Tabs in passende Leerzeichen umgewandelt; Tabs in XMLDoc-/Blockkommentaren und Stringliteralen bleiben erhalten. Die globale Ersetzung durch zwei Leerzeichen entfällt.

- `project_tools_list` und `project_tool_call` erschließen projektspezifische IDE-Erweiterungen für geladene Projekte. V1 bleibt lesend. V2 kann zusätzlich Schreibwerkzeuge deklarieren, deren Aufruf DAI erst nach Projektlese- und Projektschreibfreigabe an den Provider weitergibt.

- MCP-Anweisungen und Delphi-Skill grenzen die IDE-Prüfung auf Änderungen an Delphi-Quelldateien einschließlich INC, SQL-Skripten, Formularen, Projekt-/Gruppendateien sowie weitere Dateien mit Projektbezug oder bekanntem IDE-Puffer ein. Skriptläufe berücksichtigen mögliche Schreibziele; reine Windows- und Dateisystemdiagnosen benötigen keine vorsorgliche DAI-Abfrage.

- `project_open` arbeitet als verfolgbarer Hintergrundauftrag mit Status und Verarbeitungsphase. Speichern, Verwerfen und Abbrechen bleiben native IDE-Entscheidungen; ein Client-Timeout gilt nicht als Abbruch. Laufende doppelte Anfragen werden zusammengeführt, andere parallele Wechsel abgewiesen.
- Fenster-/Dialogdiagnose und Projektwechselstatus fragen das aktive IDE-Projekt nicht mehr synchron ab. Dadurch bleibt insbesondere der begrenzte native Fallback von `ide_windows_list` bei blockiertem Hauptthread erreichbar. Reine Wechselstatusabfragen ändern die Aktivitätsanzeige nicht.
- `dcc32_execute` und `msbuild_execute` dekodieren umgeleitete Ausgaben mit Windows-OEM statt ANSI, erkennen UTF-8-/UTF-16-BOMs und erlauben eine explizite `output_codepage`. Die verwendete Codepage wird zurückgegeben.

- Bei Portkonflikten weist DAI auf die optionale gemeinsame Portverwaltung hin. Windows Server fragt beim Speichern oder Registrieren vor der Einrichtung; normale Desktops bleiben ohne Nachfrage.

- Freie Portsuche mit gemeinsamem Bereich oder ab dem eingetragenen Port sowie exklusivem TCP-Bindetest. Eigene Ports außerhalb des Bereichs bleiben zulässig; Reservieren übernimmt ausschließlich den angezeigten Port.

- Optionale gemeinsame Windows-Portverwaltung für mehrere Benutzer und Anwendungen: sitzungsübergreifende Vergabe, dauerhafte Reservierung pro Verbindungsbereich und sichere Benutzerdateien unter ProgramData. Vorhandene Clientregistrierungen bleiben bis zur bewussten Umstellung erhalten.

- Der DAI-Toolbarbutton erhält eine persistente Tag-Kennung. Auch bei verlorenen Namen, Aktionen und Menüs wird das eigene markierte Objekt an seiner bisherigen Position wiederverwendet und verbunden; eigene markierte Duplikate werden bereinigt, fremde Buttons bleiben erhalten.

- Das neue form_component_delete löscht Komponenten samt Unterkomponenten über die native Designer-Löschaktion. Root, geerbte und eingebettete Unterkomponenten bleiben geschützt; es wird nicht automatisch gespeichert. MCP-Beschreibungen und registrierter Delphi-Skill empfehlen für DFM/FMX ausdrücklich die nativen Designerwerkzeuge.

- Vor und nach Editoränderungen über file_edit oder file_write wird der Cursor an den Anfang der ersten geänderten Stelle gesetzt. Dadurch bleibt er auch bei mehrzeiligen Einfügungen dort und Rückgängig führt an diese Stelle; identischer Inhalt lässt Cursor und Undo-Verlauf unverändert.
- Das DAI-Package beendet beim Erzeugen keine Bridge-Prozesse mehr. Das Freigeben der Bridge-EXE bleibt auf deren eigenen Build begrenzt, auch in Build.ps1 und Build+Register.cmd.
- Die Bereichsänderungen bewahren auch vorhandene Schlussleerzeilen. Der native Dateiende-Regressionstest prüft wiederholte Volltextänderungen und späteres Speichern sowie große ANSI-/Unicode-Dateien. MCP-Anweisungen und Delphi-Skill verlangen, die Anzahl abschließender Zeilenumbrüche ohne ausdrücklichen Auftrag zu erhalten.
- Server-, Client-, Codex- und Skillstatus in den Optionen sind jetzt randlose, schreibgeschützte Memos mit der Hintergrundfarbe des Dialogs. Lange Meldungen und Pfade bleiben vollständig scrollbar und mit Strg+A/Strg+C kopierbar; konkrete Registrierungsfehler sind dauerhaft in der Clientliste sichtbar.
- Ein inaktiver MCP zeigt immer Pause. Registrierungsprobleme, verfügbare Updates und gespeicherte Serverfehler überschreiben das Inaktiv-Symbol nicht mehr; alle Hinweise bleiben im Tooltip erhalten.
- Editoränderungen ersetzen nur noch die ermittelten Unterschiede über einen gemeinsamen Undo-fähigen ToolsAPI-Writer. Unveränderte Bereiche bleiben erhalten, auch wenn ein Client mit `file_write` den vollständigen Text sendet; identischer Inhalt erzeugt keinen Schreibvorgang.
- Das neue `file_edit` erlaubt mehrere gezielte, eindeutige Textersetzungen mit verpflichtendem Pufferhash. Alle Blöcke werden vor der Änderung gegen denselben Originalinhalt geprüft; Überlappungen und mehrdeutige Treffer werden abgewiesen. MCP-Anweisungen und registrierter Delphi-Skill empfehlen diesen Weg für kleine Änderungen.
- Geladene Dateien werden unabhängig von Editor-Tabs erkannt: Projektgruppe, Projekte samt DPROJ und DPR/DPK, gekoppelte PAS-/DFM-/FMX-Dateien, zusätzliche Modul-Editoren und eigenständige Textpuffer. `open_files_list` verwendet dieselbe zentrale Erkennung.
- Dateizugriffe fallen bei geladenen Dateien ohne verfügbaren IDE-Puffer nicht mehr auf den Datenträger zurück. Schreibzugriffe prüfen den Ladezustand unmittelbar vor der Änderung erneut; geladene Projekt-/Gruppenmodelle verlangen die Projektwerkzeuge. Suche und Index-Lesebatches beachten denselben Schutz.
- MCP-Anweisungen und Delphi-Skill erklären den geladenen IDE-Zustand ausdrücklich. Fehlende OTA-Unterstützung oder unerreichbares DAI erlauben keine externen Schreibänderungen an möglicherweise geladenen Dateien.
- Die sichtbare DAI-Oberfläche unterstützt Deutsch, Englisch, Französisch und Japanisch anhand der IDE-Sprachressourcen. Die offizielle RTL-Ressourcenauflösung berücksichtigt auch BDSSetLang und verzögert geladene Ressourcen. Ohne passende Sprachressource wird Englisch verwendet.
- Einstellungen, Toolbar-/Menütexte, Hinweise, Indexverwaltung, Berechtigungsdialoge, Projektbestätigungen und manuelle Registrierungsanleitungen sind lokalisiert. Lange Texte umbrechen; Indexaktionen passen ihre Breite an die Sprache an. Maschinenwerte, Konfigurationsbeispiele und rohe Diagnosen bleiben erhalten.
- Beim Öffnen des DAI-Menüs wird neben dem Hint auch der sichtbare Mauszeiger auf den Pfeil zurückgesetzt, vor und nach der Indexabfrage. Der globale VCL-Cursor bleibt unverändert, damit der Textcursor nach der Rückkehr in den Editor wieder regulär funktioniert.
- Die Indexverwaltung erstellt und aktualisiert jeden Index über denselben Button anhand der ausgewählten Zeile. Fehlende Projekt-/Gruppenindizes können dort direkt erstellt werden; die zusätzliche Combobox und der separate Projektindex-Button entfallen. Der Aktionsbereich benötigt nur noch eine Zeile.
- Projekt-/Gruppenindexdateien heißen jetzt `.dai\{Name}.projectindex.{Kennung}.sqlite` beziehungsweise `.dai\{Name}.groupindex.{Kennung}.sqlite`. Die bisherigen Pfadkennungen bleiben erhalten; alte Indexdateien werden nicht verändert. Die Berechtigungsdatei bleibt neben der Projektdatei.
- ide_status und projects_list liefern kompakte Indexhinweise für Delphi, GetIt, Projektgruppe und aktives Projekt. Jede Projektzeile enthält zusätzlich ihren eigenen Indexstatus, auch bei inaktiven Projekten. Die Abfragen lesen nur Indexmetadaten und starten keinen Aufbau.
- Die Einstellungsseite scrollt ihren Inhalt selbst innerhalb der verfügbaren IDE-Seitenfläche. Auch bei kleinen Optionsfenstern bleiben die unteren Einstellungen erreichbar; das Scrollen hängt nicht mehr von einer zusätzlichen ScrollBox des IDE-Hosts ab.
- SQLite-Verbindungen aktivieren FireDAC LockWait ausdrücklich. Dadurch wirkt die bereits konfigurierte Wartezeit von fünf Sekunden; kurzzeitige parallele Lesezugriffe lassen Index-Commits nicht mehr sofort mit „database is locked“ abbrechen.
- Globale Indexfehler zeigen ihre konkrete Ausnahme und Verarbeitungsphase. Aufbau-Beginn und Fehlerbericht werden gemeinsam veröffentlicht; scheitert dies, bleibt der vorherige Indexstatus erhalten. Nicht gespeicherte aktuelle Fehler bleiben in den lokalen Details verfügbar, ohne private Texte in freie MCP-Metadaten aufzunehmen.
- Die Indexverwaltung zeigt die Größe jeder SQLite-Indexdatei in KB oder MB. Datei-, Deklarations- und Fortschrittszahlen verwenden die regionalen Tausendertrennzeichen.
- „Fehlerdetails …“ und ein Doppelklick auf den Index öffnen vollständige, kopierbare Dateipfade und Fehlergründe. Dateifehler, letzter Abschlusszustand, allgemeine Fehler-/Abbruchgründe und Zeitpunkte bleiben in SQLite erhalten. Alte unterbrochene Aufbauten ohne aufgezeichneten Grund werden ausdrücklich als unbekannt erklärt.
- Das zusätzliche 2-MiB-Limit des Indexers entfällt; es gilt der gemeinsame 16-MiB-Textschutz. Große Quellen werden einzeln verarbeitet; begrenzte UTF-8-Editorsnapshots und Speicherbudgets verhindern große gleichzeitige Lesepakete. MSHTML.pas mit 3,8 MiB wurde vollständig geprüft.
- Freie MCP-Statusabfragen zu Projekt-/Gruppenaufträgen zeigen Fehlerzahlen, aber keine möglicherweise privaten Dateifehlertexte. Die vollständigen Berichte bleiben in der lokalen Indexverwaltung zugänglich.
- Die Indexverwaltung misst die Höhe umgebrochener Hinweis- und Statustexte nach Fensterbreite, Schrift und DPI. Der untere Status bleibt vollständig sichtbar; die Hinweise oben stehen mit kompaktem Abstand untereinander.
- Interne SQLite-Schreibbefehle verwenden den direkten FireDAC-Ausführungsweg statt des zusätzlichen Timeout-Workers je SQL-Befehl. Öffentliche SQL-Abfragen bleiben auf zwei Sekunden begrenzt; getrennte SQLite-Caches erhalten lesende Zugriffe während Schreibpaketen.
- Indexaufbau bündelt IDE-Leseabfragen und SQLite-Transaktionen für bis zu 32 Dateien. Offene Editorpuffer bleiben maßgeblich; Datei-I/O, Decodierung, Hash und Parser laufen im Hintergrund. Fehlerhafte Dateien werden einzeln zurückgerollt.
- Alle registrierten Starthelfer erhalten weiterhin zentral die aktuelle DAI-Version; die README und zusätzliche Tests unterscheiden diesen Aufruf von der normalen STDIO-Brücke.
- Der Suchindex-Stash wurde mit den aktuellen Berechtigungen, manueller Clientregistrierung und Hint-Abbruch zusammengeführt. Die Indexeinträge stehen ganz unten im DAI-Menü, nach den IDE-/Projektrechten.
- Das Iconmenü listet nach einem Trennstrich die Deklarationsindizes. Fehlende Projekt-/Gruppenindizes sind deaktiviert; die Indexverwaltung bleibt zum Erstellen erreichbar.
- Eine nicht modale Indexverwaltung zeigt Datum, Zustand und Umfang. Erstellen/Aktualisieren laufen ausdrücklich als Hintergrundauftrag; Löschen betrifft nur den gewählten Index. Projektwechsel werden über gebundene Identitäten erkannt.
- Nach geänderter Projektgruppenzuordnung verlangen Indexsuchen und SQL-Abfragen eine Aktualisierung. Erfolgreiche Builds speichern die gebundene Projektliste; unvollständige Builds geben keine Daten entfernter Projekte frei.
- SQLite-Indizes erfassen Deklarationen mit Zeilenbereichen, Signaturen und vier Sichtbarkeitstexten. `strict` wird normalisiert; Getter-/Setter-Namen werden ausgelassen. Gemeinsame Dateien sind dedupliziert, Aktualisierung erfolgt anhand des Inhaltshashes.
- project_index_status/build/delete, symbols_search/query und ide_ai_status ergänzen MCP. Fehlende/veraltbare Indizes lösen keinen automatischen Aufbau aus; aktuelle Quellen bleiben maßgeblich. Berechtigungen werden für alle Projekte der Gruppe geprüft.
- SQLite verwendet Standard-FireDAC-Pakete mit statischem Treiber. SQL ist lesend, parameterisiert, zeilenbegrenzt und nach zwei Sekunden unterbrechbar. Unterbrochene Indizes bleiben als unvollständig erkennbar.
- Der Delphi13-OTA-KI-Statusadapter erkennt Provider ohne Modellanfrage. In der laufenden IDE wurden OpenAI mit Chat/Instruction erfolgreich erkannt; keine Zugangsdaten verändert oder gelesen.
- Ein separater DelphiLSP13-Test bestätigt documentSymbol mit Struktur/Signaturen/Bereichen, ohne workspaceSymbolProvider. Der produktive Index nutzt zunächst den lokalen Parser; LSP wurde als alternative Quelle geprüft.

## 1.2.35

- Das eigene Popupmenü des DAI-Buttons ruft im OnPopup Application.CancelHint auf. Bereits sichtbare sowie noch wartende VCL-Hints werden vor dem Öffnen abgebrochen, damit sie das Menü nicht verdecken.

## 1.2.34

- Die rechten Berechtigungsbuttons zeigen ausschließlich ihr zentriertes Schildsymbol. Eine von der VCL automatisch aus dem Komponentennamen erzeugte Caption wird entfernt; Tooltip und Funktion bleiben erhalten.

## 1.2.33

- Die Clientregistrierung bietet „Manuell registrieren…“ mit kopierbaren Verbindungsdaten und Konfigurationsbeispielen für den ausgewählten Client. HTTP-URL und Bearer-Header, STDIO-Brücke und Starthelfer verwenden die aktuellen Eingabefelder sowie die ausgewählte gemeinsame oder IDE-eigene Verbindung. Das Öffnen speichert keine Einstellungen und verändert keine Registrierung.
- „Manuell registriert“ unterdrückt im DAI-Button ausschließlich den Hinweis auf eine fehlende Registrierung. Aktualisierungs-, Prüf- und Fehlerhinweise behalten ihren Vorrang. Die Bestätigung wird erst beim Speichern oder Registrieren wirksam und für gemeinsame sowie IDE-eigene Verbindungen getrennt gespeichert.

## 1.2.32

- Berechtigungen nach Aktion und Projektzugehörigkeit aufgeteilt: feste Lesefreigabe für Delphi/GetIt und IDE-Informationen, globale IDE-/DAI-Änderungen, Projektlesen, Projektschreiben, Kompilieren und Ausführen einschließlich Debuggen. Projektoptionen verwenden dieselben Rechte wie die Projektdateien; neue Projekte verwenden den globalen Standard.
- Zusätzliche schreibgeschützte Verzeichnisse bieten „Lesen immer erlaubt“. Andernfalls gilt das Projektleserecht. Geöffnete Dateien verwenden ebenfalls Projektrechte; Referenzlesefreigaben werden vorrangig geprüft. Offene Dateien werden weiterhin über den IDE-Puffer geändert.
- Die Checkbox „Auswahl für globales Setting“ ersetzt die Übernahme für niedrigere Erlaubnisstufen. Globale Änderungen setzen die entsprechende Ausnahme des aktuellen Projekts auf Default zurück. Explizite Projektvorgaben haben Vorrang vor globalen Laufzeitfreigaben.
- Tooltip und Dropdown des DAI-Buttons zeigen die Rechte für IDE und Projekt. Die beiden Einträge unter einem Trennstrich öffnen die Einstellungen. Menüänderungen bleiben während eines geöffneten Menüs zurückgestellt.
- Berechtigungsdateien sind vor MCP-Dateischreibzugriffen geschützt, einschließlich Windows-Dateinamenaliasen. Nicht deklarierte Werkzeugargumente werden vor der Projektzuordnung abgewiesen.
- Neue Einstellungen verwenden PermissionsV2 und Projektdateischema 2; alte Berechtigungen werden nicht migriert. Optionen bleiben bis zum Speichern ein Entwurf.

## 1.2.31

- Bekannte MCP-Toolaufrufe werden lokal je Kalendermonat unter HKCU\Software\DelphiAI\DAI\UsageLog\YYYY_MM als 64-Bit-Zähler gespeichert, gemeinsam für alle Delphi-Versionen und Architekturen. Auch Aufrufe des Starthelfers werden erfasst; HTTP und STDIO-Brücke zählen denselben Aufruf nicht doppelt.
- Gezählt werden Aufrufversuche einschließlich Fehlern und Berechtigungsablehnungen. Technischer Verbindungsaufbau, Discovery, Ping, Werkzeuglisten, Benachrichtigungen, Sitzungsende und unbekannte Toolnamen zählen nicht. Argumente, Inhalte und Ergebnisse werden nicht gespeichert.
- Status-, Projekt- und reine Dateilisten aktualisieren das Aktivitätssymbol nicht mehr. Inhaltszugriffe, Compileroptionsabfragen und Änderungen bleiben sichtbar; Dateilisten mit Inhaltsfilter werden anhand ihrer Argumente erkannt.
- Die DAI-Optionen bieten einen per Tastatur erreichbaren Link zum Nutzungszähler-Pfad im Registrierungs-Editor. Der Link speichert keine offenen Einstellungsentwürfe. Auswertung, Diagramme und Upload sind noch nicht implementiert.
- Ein benutzerbezogener Mutex schützt gleichzeitige Zähleränderungen. Statistikfehler unterbrechen keine Toolaufrufe; bei nicht verfügbarer Registry/Sperre kann ein Zählschritt ausfallen.

## 1.2.30

- Ein zusätzlicher Toolbarzustand zeigt „Neue DAI-Version verfügbar“ mit blauem Aufwärtspfeil und optionaler Versionsangabe im Tooltip. Der Zustand ist für eine spätere Updateprüfung vorbereitet und zunächst ausgeschaltet.
- SetUpdateAvailable setzt oder löscht den bekannten Updatehinweis im Hauptthread, auch vor dem Toolbaraufbau. Fehler, Zugriffszustände und Registrierungsprobleme behalten Vorrang; offene Menüs bleiben stabil. Es erfolgt keine Netzwerkabfrage.

## 1.2.29

- Das DAI-Toolbaricon zeigt fehlende KI-Registrierung mit violettem Fragezeichen und veraltete oder prüfbedürftige Registrierung mit orangefarbenem Warnsymbol. Tooltip und Beschriftung erläutern den Zustand.
- Aktuelle und frühere MCP-Zugriffe behalten während der bisherigen 15-Sekunden-/15-Minuten-Zeitfenster Vorrang vor Registrierungshinweisen; Serverfehler bleiben vorrangig.
- Prüfung nach Package-Start, Serverwechsel, Registrieren, Deregistrieren, Bereinigen und gespeicherten Optionen; keine Dateiabfragen bei gewöhnlichen Statusticks. Nicht genutzte Clients lösen keinen Updatebedarf aus.
- Die Prüfung berücksichtigt den aktuellen Verbindungsbereich, notwendige Codex-Skillaktualisierungen und Konflikte, ohne Registrierungen oder Optionsentwürfe zu ändern.

## 1.2.28

- Die DAI-Optionen bieten „Registrierungen suchen und entfernen“. Der Dialog findet auch DAI-Verbindungen anderer Delphi-Versionen und Profile in den bekannten Clientdateien sowie alte Codex-Registrierungen unter APPDATA.
- Client, Server-/Starthelfername, Bereich und Konfigurationspfad werden ohne Zugangsdaten angezeigt. Ein ausgewählter unveränderter verwalteter Eintrag kann unabhängig von der alten IDE mit Sicherung entfernt werden.
- Vollständige Konfigurations-/Verwaltungs-/Blockhashes und erneute Prüfung vor dem Schreiben schützen Änderungen nach der Suche. Fremde, manuell veränderte oder beschädigte Einträge werden nicht automatisch entfernt.
- Suche und Bereinigung speichern keine Optionsentwürfe und wechseln keine Verbindungsdaten. Andere Bereiche und MCP-Server bleiben erhalten; ein gemeinsamer Codex-Skill bleibt bei weiteren DAI-Registrierungen bestehen.
- Native Tests prüfen Suche, gezieltes Entfernen, fehlende IDE-/Bridge-Dateien, veraltete Treffer, manipulierte Verwaltungsdaten, alle Clientformate und den tatsächlichen VCL-Dialog unter Win32 und Win64.

## 1.2.27

- Die Clientregistrierung trennt gemeinsame und IDE-spezifische Verbindungsdaten: Gemeinsam bleiben dai/dai_start, lokal entstehen beispielsweise dai_bds22_0/dai_bds22_0_start oder dai_bds37_0/dai_bds37_0_start.
- Eigene IDE-Profile erhalten eine stabile zusätzliche Kennung. Registrieren, Aktualisieren, Status und Deregistrieren betreffen nur den ausgewählten Bereich; andere Versionen und die gemeinsame Registrierung bleiben erhalten.
- Codex verwendet getrennte Verwaltungsblöcke, andere Clients getrennte Verwaltungsdateien mit geprüfter Bereichsidentität. Bestehende globale Registrierungen bleiben kompatibel und werden beim lokalen Registrieren nicht ungeprüft übernommen.
- Die DAI-Optionen und ide_status zeigen die tatsächlichen Registrierungsnamen. Der gemeinsame Skill erklärt die Auswahl der passenden Verbindung und bleibt erhalten, solange weitere Codex-Registrierungen bestehen.
- Isolierte Tests prüfen gemeinsame und lokale Registrierungen mit unterschiedlichen Zugangsdaten, Updates, Deregistrierung, Profile, Konflikte sowie JSON-, YAML-, JSON5- und TOML-Konfigurationen.

## 1.2.26

- Das PreBuild-Ereignis der DAI.dproj beendet laufende DAI.McpBridge.exe-Prozesse mit taskkill vor dem Package-Build, damit die anschließend gebaute Bridge-EXE überschrieben werden kann.
- Der PreBuild-Aufruf zum Beenden der Bridge liefert auch ohne laufenden Bridge-Prozess Exitcode 0 und erzeugt dadurch keinen Exec-Fehler in der IDE. Es werden keine Kindprozesse beendet; eine vom Helfer gestartete Delphi-IDE läuft weiter. STDIO-Clients müssen ihre Bridge-Verbindung danach neu herstellen.
- project_open fügt DPR/DPK/DPROJ standardmäßig der aktuellen Projektgruppe hinzu; project_create erstellt ebenfalls in dieser Gruppe. Vorhandene Einzelprojekte bleiben erhalten.
- Beide Werkzeuge unterstützen close_others=true zum vorherigen Schließen der aktuellen Gruppe. Native Speicherrückfragen und Abbrechen bleiben wirksam; GROUPPROJ/BDSGROUP/BPG ersetzt die Gruppe weiterhin grundsätzlich.
- MCP-Werkzeugbeschreibungen, beide Schema-/Skillvarianten und README erklären Standardverhalten und ausdrücklichen Gruppenwechsel.
- Port und Bearer-Token werden standardmäßig versions- und profilübergreifend gemeinsam gespeichert. Eine neue Option erlaubt weiterhin getrennte Verbindungsdaten pro IDE-Profil; vorhandene lokale Werte bleiben erhalten.
- Die erste gemeinsame Verwendung übernimmt vorhandene Verbindungsdaten. Bereichswechsel zeigen gespeicherte Zielwerte, erhalten Dialogentwürfe und werden erst beim Speichern oder Registrieren wirksam.
- Bereits geladene IDEs aktualisieren unveränderte Verbindungsdaten vor einem inaktiven Serverstart; unverändertes Speichern überschreibt keine neueren gemeinsamen Werte. Isolierte Registry-, Options- und Laufzeittests prüfen Migration und Wechselverhalten.

## 1.2.25

- Die DAI-Option „KI darf die Delphi-IDE starten und beenden“ ist standardmäßig aktiviert und gilt gemeinsam für alle Delphi-Versionen und Profile des Windows-Benutzers.
- Eine deaktivierte Freigabe sperrt IDE-Start, normales Schließen und erzwungenes Beenden über den Helfer sowie das normale Schließen über DAI. Die Freigabe wird bei jedem Aufruf und unmittelbar vor der Prozessaktion neu gelesen.
- dai_start bleibt registriert; delphi_status und ide_status melden die Freigabe und den Sperrgrund. Änderungen brauchen keine erneute Clientregistrierung.
- Unveränderte Optionsdialoge und andere Settings-Speicherungen überschreiben keine Freigabe aus einer parallel laufenden IDE. Ungültige oder unlesbare Freigabewerte sperren Prozessaktionen.
- Isolierte Tests prüfen nachträgliches Sperren und Freigeben eines laufenden Helfers sowie die Sperre vor verzögertem WM_CLOSE, ohne die echte Benutzerfreigabe zu ändern.
- Laufzeit-Fragedialoge zeigen den tatsächlichen Projekt- oder globalen Bereich der Anfrage an; Hinweise zu dauerhaften und Session-Entscheidungen verwenden diesen Bereich.
- Die Berechtigungsoptionen zeigen globale und projektbezogene ComboBoxen mit jeweils 190 Pixeln nebeneinander. Ein Schild-Iconbutton je Zeile öffnet den Dialog für das angezeigte aktive Projekt, sonst global; ohne aktives Projekt ist die Projektspalte deaktiviert.
- „Default“ kennzeichnet geerbte Projektberechtigungen und entfernt beim Speichern eine eigene Vorgabe. Nur bearbeitete Werte werden übernommen; unveränderte Vererbung und bestehende Entwürfe bleiben erhalten.
- Der bei Registrierung erzeugte Codex-Skill verknüpft Delphi-Anfragen ausdrücklich mit DAI und verlangt vor Dateiänderungen die Prüfung auf aktive DAI-Verbindungen und offene IDE-Puffer.
- Skill und MCP-Verbindungsanweisungen schützen ungespeicherte Benutzeränderungen und erklären den gemeinsamen PAS-/DFM-Editor-Tab sowie das erneute Lesen nach dem Ansichtswechsel. Klassische Initialisierung und moderne Erkennung liefern dieselben Kernhinweise.

## 1.2.24

- Die Bridge bietet mit --launcher den eigenständigen STDIO-MCP-Server dai_start; Initialisierung und Werkzeugliste funktionieren ohne laufende IDE.
- delphi_start startet die bei der letzten Clientregistrierung hinterlegte bds.exe und wartet begrenzt auf DAI-Bereitschaft.
- delphi_status trennt Helferversion, registrierten DAI-Stand, IDE-Prozesse mit Version und Architektur sowie den tatsächlich antwortenden DAI-Server.
- delphi_stop bietet normales WM_CLOSE und ausdrücklich gewähltes TerminateProcess; Prozessidentität und tatsächliches Ende werden geprüft, ohne automatische Eskalation.
- Die Clientregistrierung ergänzt dai_start und schützt fremde oder veränderte Einträge. Exakter Host-EXE-Pfad und besondere IDE-Profile werden übernommen.
- Isolierte Tests prüfen beide Architekturen, Offline-MCP, Prozessstart und normales/abgebrochenes/erzwungenes Schließen ohne Eingriffe in eine echte Delphi-IDE.

## 1.2.23

- Das Arbeitsverzeichnis heißt Work; Testskript und Git-Ignore verwenden dieselbe Schreibweise.
- Alle Build-Ausgabeverzeichnisse liegen direkt unter Build. Plattform, Konfiguration und Ausgabeart werden mit Bindestrichen verbunden, zum Beispiel Win32-Debug-Dcu.
- Package- und Bridge-DCUs sowie Testausgaben und generierte Testquellen verwenden das flache Verzeichnislayout. EXE, BPL und DCP bleiben gemeinsam unter Build\Win32 beziehungsweise Build\Win64.
- Testdaten mit erforderlicher Verzeichnishierarchie verwenden temporäre Fixture-Verzeichnisse.
- Statussymbole im 16×16-Toolbaricon sind einen Pixel größer. Play und Pause unterscheiden sich durch kräftigeres grünes Dreieck beziehungsweise ein deutliches graues Pausesymbol; Fehler erscheinen als rotes X.
- Ein gelber Kreis zeigt MCP-Zugriff in den letzten 15 Sekunden, ein ockerfarbener Kreis Zugriff innerhalb der letzten 15 Minuten. Danach erscheint wieder Play; inaktive Server und Fehler behalten ihre eigenen Symbole.
- Der HTTP-Server erfasst MCP-Zugriffe mit einem atomaren monotonen Zeitstempel. Der bestehende Statustimer liest diesen ohne Worker-/UI-Aufrufe; Health- und abgewiesene Transportanfragen zählen nicht.
- Isolierte Tests prüfen Zeitgrenzen, Vorrang der Grundzustände, Aktualisierung nach Popupende sowie alle fünf Symbole in fünf Auflösungen.

## 1.2.22

- EXE, BPL und DCP verwenden je Plattform das gemeinsame Ausgabeverzeichnis Build\Win32 beziehungsweise Build\Win64 ohne Debug/Release im Pfad.
- DCUs und Bridge-DCUs bleiben je Plattform und Konfiguration getrennt. Build.ps1 und damit Build+Register.cmd verwenden das neue Ausgabeziel.
- Die optionale Package-Registrierung ersetzt passende alte DAI-Einträge sowohl aus dem gemeinsamen Ausgabeordner als auch aus den bisherigen Debug-/Release-Verzeichnissen.

## 1.2.21

- Die DAI-Werkzeugleiste stellt Status- und Layoutaktualisierungen während geöffneter IDE-Menüs zurück. Nach dem Schließen übernimmt der nächste Refresh den aktuellen Zustand.
- Das DAI-Dropdown verwendet feste Tastenkürzel. Der 500-ms-Statustimer entfernt dadurch keine von der VCL ergänzten Kürzel und baut das angezeigte Menü nicht wiederholt neu auf.
- Isolierte VCL-Tests prüfen echte native Popups über mehrere Timerzyklen sowie nachgeholte Statusänderungen ohne Eingriffe in die laufende Delphi-IDE.
- Der Toolbar-Test-Runner liest Prozessausgaben asynchron und meldet bei Zeitüberschreitungen die erreichten Prüfabschnitte. Die Gesamtsuite ist auf 300 Sekunden je Architektur begrenzt, gezielte Tests auf 120 Sekunden.

## 1.2.20

- Build.ps1 benennt eine durch Dateisperren blockierte Ausgabe-BPL bei Compilerfehler F2039 nach *.bpl.deleted um und wiederholt den Package-Build einmal. Vorhandene Sicherungen werden ersetzt; ebenfalls gesperrte Sicherungen erhalten einen nummerierten Ausweichnamen.
- form_components_search und form_components_select suchen beziehungsweise selektieren geladene Designerkomponenten; Namenssuche unterstützt optional RegEx, Klasse und Parent sind zusätzliche Filter.
- form_component_properties liest einzelne und verschachtelte Properties; form_component_set_property setzt Werte einschließlich Name über die offiziellen Designer-Propertyeditoren.
- form_component_move ändert Position und Größe sowie optional den visuellen Parent. Native Parentwechsel werden dem Designer als Änderung gemeldet.
- form_palette_list liest Komponenten und Kategorien der IDE-Palette; form_component_create fügt registrierte Klassen über IOTAFormEditor.CreateComponent ein.
- Parentwahl unterstützt explizite Container, aktuelle Auswahl, deren Parent und Formularwurzel. Auswahlfallback und Containereignung werden geprüft.
- Die Werkzeuge arbeiten im geladenen Designer und speichern weder Formular noch PAS-Unit automatisch. Mutationen benötigen Lese- und IDE-Bearbeitungsrechte und bleiben auf Workspace-Dateien beschränkt.
- README und generierter IDE-Skill beschreiben die Designeroperationen und ihre Grenzen; isolierte SDK- und MCP-Fixtures prüfen Verhalten und Berechtigungsreihenfolge ohne Änderungen an Benutzerformularen.

## 1.2.19

- debugger_evaluate wertet Ausdrücke im angehaltenen Prozess/Thread über ToolsAPI aus. debugger_modify prüft die Beschreibbarkeit und weist im selben SDK-Vorgang einen neuen Wert zu.
- debugger_cursor_expression liest eine sichtbare einzeilige Auswahl oder einen einfachen Delphi-Zugriff am Cursor; use_cursor übernimmt Ausdruck und Quellkontext in Auswertung oder Änderung.
- debugger_evaluation_status liefert verzögerte Ergebnisse über request_id, einschließlich Fehlern, Zeitüberschreitung und Änderungsstatus. Ein Timeout bricht die Debuggee-Operation nicht ab.
- Seiteneffekte sind beim Auswerten standardmäßig abgeschaltet; Properties/Funktionsaufrufe und Wertzuweisungen verlangen Ausführungsrechte. Prozess-/Threadziele werden vor Berechtigungsdialogen gebunden.
- debugger_expression_ui ruft die nativen Editoraktionen zum Hinzufügen einer Überwachung, Übernehmen des Cursorausdrucks, Auswerten/Ändern und Untersuchen auf; asynchrone Statusabfragen melden die tatsächliche Ausführung.
- Die öffentliche ToolsAPI bietet keine CRUD-Schnittstelle für die IDE-Watchliste. Auflisten, Bearbeiten und Löschen werden deshalb ausdrücklich als nicht unterstützt ausgewiesen.
- README und generierter IDE-Skill erläutern Ausdrucksparameter, Cursorgrenzen und verzögerte Änderungen. Native SDK-Fixtures prüfen die Funktionen ohne Eingriffe in einen echten Benutzer-Debuggee.

## 1.2.18

- options_search liest echte IDE-/Projekt-Optionsnamen und Typen mit deutschen/englischen Suchaliasen; die Suche öffnet kein UI und liest keine Werte. Der gecachte IDE-Insight-Katalog kennzeichnet unbekannte Vollständigkeit/Aktualität.
- options_open öffnet Projekt-/IDE-Optionen oder IDE Insight über die öffentliche SDK. Explizite Optionen bevorzugen die IDE-eigene Navigation eines eindeutigen echten Options-Insight-Eintrags; Standard-VCL-Controls ergänzen Seiten-, Editfeld- und Zeilenfokus.
- Modale Optionsdialoge öffnen asynchron; request_id ermöglicht eine lesende Statusabfrage einschließlich erreichtem Fokus, Fehlern und geschlossenem Dialog.
- Explizite Konfiguration/Plattform ändern die aktive Projektauswahl; Optionenwerte und Projektdateien werden dabei nicht automatisch geschrieben. Projektwechsel bleiben über project_activate ausdrücklich.
- IDE Insight unterstützt Suchfilter und Suchfeldfokus. Ein reiner Suchaufruf führt nichts aus; native Optionsnavigation führt ausschließlich einen eindeutig angeforderten Optionseintrag aus, keine allgemeinen Commands-/Datei-/Build-Einträge. Öffnen benötigt Lese-, IDE-Bearbeitungs- und Ausführungsrechte.
- Private Sondercontrols melden einen ausdrücklichen Status; ein öffentlicher Popup-Ergebnisindex wird nicht behauptet. README und generierter IDE-Skill erläutern Parameter, Status und Ausgabepfad-Beispiele.

## 1.2.17

- projects_list bündelt die Basisinformationen aller geöffneten Projekte: aktive Auswahl, EXE/DLL/Package, SDK-Anwendungs-/Frameworktyp, aktive Konfiguration/Plattform und Ausgabeziel.
- ProjectVersion nennt das DPROJ-Format. Packages ergänzen Description, Runtime-/DesignTime-Verwendung, automatischen/manuellen Build sowie Registrierung, Aktivierung und Ladezustand des aktuellen Ausgabeziels in dieser IDE.
- Vorhandene Felder bleiben erhalten; unbekannte Zusatzwerte werden ausdrücklich als null zurückgegeben. Ausführliche Konfigurations-/Plattform- und Optionsabfragen bleiben separat verfügbar.
- package_is_installed liest Package-Registrierung, Aktivierung und Ladezustand; installed entspricht registered und unbekannte Zustände bleiben null.
- package_install und package_uninstall wählen ein geöffnetes Package-Projekt oder eine vollständige BPL-Datei und verwenden die öffentliche ToolsAPI. Kein automatischer Build oder Projektwechsel; Deinstallation löscht die BPL nicht und unterstützt verwaiste Registrierungen.
- Installation prüft Package-Typ und IDE-Architektur. Mutationen verlangen Lese-, IDE-Bearbeitungs- und Ausführungsrechte; laufendes DAI, feste IDE-Packages und geladene Abhängigkeiten erhalten gezielte Schutzprüfungen.
- README und generierter IDE-Skill erklären die kompakte Projektübersicht und Package-Verwaltung; native OTA-Fixtures prüfen die Packageoperationen ohne echte Installation in der Benutzer-IDE.

## 1.2.16

- source_search unterstützt optional RegEx für query sowie einen zusätzlichen filename_regex-Filter auf den Dateinamen; bestehende Glob-/Interfaces-/Editorpufferregeln bleiben erhalten.
- directory_files_list, project_directory_files_list und reference_files_list ergänzen Dateinamen-RegEx und wörtliche oder RegEx-Inhaltsfilter für vollständige aktuelle Editor-/Designer- bzw. codierungstreue Dateiinhalte.
- RegEx werden je Suche wiederverwendet; Syntaxfehler und überschrittene Ausführungsgrenzen werden ausdrücklich gemeldet. Unlesbare, binäre und übergroße Inhalte werden bei Dateilisten nicht als fehlende Treffer ausgegeben.
- Fehlende file_patterns und optionale Zahlen verwenden zuverlässig ihre Standards; leere/kurze Textdateien und abgeschnittene UTF-8-Sequenzen bleiben auch bei vollständiger boolescher Auswertung sicher.
- Native Regressionen prüfen RegEx, Inhaltsfilter sowie die tatsächlichen MCP-Schemata, Argumentweitergabe und Leseberechtigungen für alle vier Suchwerkzeuge.
- README und generierter IDE-Skill erklären Parameter, kombinierte Filter und RegEx-Beispiele einschließlich JSON-Escaping.

## 1.2.15

- Nach tatsächlichem Verbreitern der Fehlersuche-Toolbar wird der gemeinsame Parent mit Realign vollständig ausgerichtet; benachbarte Toolbars erhalten das neue Layout.
- Normale Statusaktualisierungen und bereits ausreichend breite Toolbars lösen keine zusätzliche Ausrichtung aus. Parentzugriff bleibt auf lebende, fertig geladene Controls mit vorhandenem HWND beschränkt.
- Native VCL-Tests prüfen zwei benachbarte Toolbars, vollständige Bandausrichtung sowie erhaltene Nachbarbreite und unveränderte Position bei Statusupdates.

## 1.2.14

- Fünf MCP-Werkzeuge für Projektaktivierung, Konfigurationsübersicht sowie Lesen, Setzen und echtes Entfernen von Projektoptionen.
- Schreibziele verlangen eine ausdrückliche Konfiguration und Plattform; Basiskonfiguration und alle Plattformen bleiben gezielt erreichbar.
- Gelesene Optionen nennen lokale/effektive Werte, Herkunft, Eltern-/Plattformkandidaten und Listenmerge. Mehrdeutige Quellen bleiben ausdrücklich unbekannt. Remove stellt Vererbung wieder her.
- Eigene Leerwerte unterstützen neun native Delphi-Listen mit ausdrücklichem replace; andere leere Setter werden vor Änderungen abgewiesen. Der angewandte Merge-Modus wird geprüft.
- Zugriff nur auf das aktive Projekt; Änderungen bleiben bis project_save im IDE-Zustand. Referenz- und Reparse-Schreibschutz bleibt wirksam.

## 1.2.13

- Delphi-11-kompatibler parameterloser UTF-8-Decoder; optionale Code-Insight-Erweiterung wird mit Declared ausgeklammert und pro Provider abgefragt, mit Fallback auf den älteren Callback.
- Package verwendet LIBSUFFIX AUTO: BPL-Namen enthalten die Compiler-Package-Version; der Build prüft ausschließlich die tatsächlich neu geschriebene versionierte BPL.
- Nach Buttonaufbau, Wiederverwendung und Altlastenbereinigung erhält die Fehlersuche-Toolbar den fehlenden horizontalen Platz bis zum tatsächlichen nativen DAI-Buttonrechteck.
- Die Anpassung prüft die native Buttonidentität und respektiert DPI und Größenbeschränkungen. Position, Höhe und bereits größere Breiten bleiben erhalten; normale Refreshes verändern die Breite nicht.
- ReadOnly-Fensterinspektion nennt bei unsensiblen ToolButtons VCL-/Native-Rechtecke, Clientbereich, native Sichtbarkeit und Bildbestand. Vorhandene HWNDs werden gelesen; die Diagnose erzeugt keine neuen Handles.

## 1.2.12

- Ein öffentlicher ToolsAPI-Toolbar-Lesenotifier erfasst den ursprünglich benannten DAI-Button vor Delphis Namensnormalisierung; Aktion und Menü werden nach dem Lesen erneut zugeordnet.
- Beim Desktoprestore wird genau der erfasste eigene Button wiederverwendet. Ein weiterer anonymer DAI-Button entsteht dadurch nicht; Objektidentität, Besitzer und offizielle Debug-Toolbar werden geprüft.
- Ein einzelner bestätigter Altrest wird nur unmittelbar nach erfolgreicher Wiederverwendung des ursprünglich benannten DAI-Eintrags bereinigt. Die allgemeine Altlastenmigration bleibt auf drei bis fünf begrenzt.
- Schwache VCL-Freigabebenachrichtigungen und vor der Abmeldung getrennte Notifier verhindern Rückrufe auf bereits freigegebene Controller; mehrdeutige oder fremd verknüpfte Controls bleiben erhalten.

## 1.2.11

- Altbutton-Migration verwendet die eindeutige Rückkehr-Aktion aus der offiziellen IDE-ActionList; die IDE stellt Standardbuttons ohne Komponentennamen wieder her.
- Drei bis fünf verifizierte vollständig inerte Altbuttons direkt vor dem eigenen DAI-Button werden entfernt; Objektidentität, Nachbarschaft und alle Schutzbedingungen bleiben erforderlich.
- Dieselbe begrenzte Prüfung erfolgt auch nach späterem Desktoprestore bei erhaltenen Controls. Im Abbau befindliche Toolbars, Actionlisten, Buttons und Aktionen werden ausgespart.

## 1.2.10

- Listener- und angenommene HTTP-Sockets werden über geprüftes SetHandleInformation nicht vererbbar gesetzt. IDE-Kindprozesse behalten nach Stop keine geerbten DAI-Sockets.
- Echter Kindprozess-Regressionsfall reproduziert den alten Listener trotz geschlossenem Parent-Handle; nach Fix ist derselbe Port bei lebendem Kind sofort frei.
- Toolbar-Aktion gehört dem stabilen Besitzer der IDE-ActionList; VCL-Streaming kann sie ohne unauflösbaren .Owner-Pfad wiederfinden.
- Beim Entfernen werden alle Toolbar-Clients derselben DAI-Action-Objektidentität beseitigt. Eng begrenzte Migration der bestätigten drei/vier inerten Altbuttons hinter RunUntilReturn.
- ReadOnly-Fensterinspektion nennt Eltern/Besitzer und bei nicht sensiblen ToolButtons Action, Bild und Dropdown-Verknüpfung; sensible Controls bleiben ausgespart.

## 1.2.9

- Toolbar erhält transparente Serversymbole für inaktiv, aktiv und Fehler; native 16×16-Glyphen und größere Auflösungen über INTAServices280.AddImage.
- ActionList wird vor dem ImageIndex zugeordnet, damit die IDE-Bildliste den initialen Bildnamen korrekt setzt; isolierter BPL-Unload-/Reload-Vertrag geprüft.
- Listener wird auf dem IDE-Hauptthread geschlossen, danach werden wartende HTTP-Arbeiter mit Synchronize-Verarbeitung vollständig beendet.
- Reentrante Start-/Übernahmeaufrufe während Stop werden auch vor idempotenten Kurzschlüssen abgewiesen; Socketbindungen erst nach vollständigem Drain freigeben.
- Stop prüft die eigenen ehemaligen Socket-Handles; Fehler nennen Listenerzustand und die zugrunde liegende Winsock-Exception. Fremde Handles werden nicht geschlossen.
- Native Server-Lifecycle-Regressionen mit echtem HTTP-Verkehr, sofortigem Wiederbinden und Instanzwechsel, statisch sowie mit Hersteller-/IDE-Indy-Packages.
- PNG-Glyphen verwenden Delphis vorhandenes Standardpackage vclimg; weiterhin keine GetIt-Abhängigkeit.

## 1.2.8

- Fensterschließbefehle werden vor der Berechtigungsprüfung normalisiert; auch Großschreibung und umgebende Leerzeichen verlangen die zusätzliche Ausführungsfreigabe.
- Threadlisten und Stacktrace wählen OS-Prozess-/Thread-IDs aus den von Delphi gedebuggten Prozessen; mehrere Prozesse und gedebuggte Subprozesse werden berücksichtigt.
- Stacktrace eines angehaltenen aktuellen oder ausgewählten Debuggerthreads mit Frame-/Zeichenlimit über die öffentliche ToolsAPI auslesen.
- Compiler- und Debuggerlog getrennt lesen: letzte 50 Einträge als Standard, Anzahl begrenzen oder einzelnen Index auswählen; Zeichenlimit und Kürzungsstatus.
- DAI-Schaltfläche in Delphis bestehender Fehlersuche-Toolbar zeigt Serverzustand und Port; Klick startet/stoppt, Dropdown öffnet Optionen oder setzt Sitzungsfreigaben zurück.
- IDE-Fenster minimieren, wiederherstellen, Vorder-/Hintergrund anfordern und normal schließen; der HTTP-Schließauftrag wird vor WM_CLOSE bestätigt.
- Optionsseite zeigt Skill und dynamischen MCP-Werkzeugkatalog; Clientdetails sind ohne zusätzliche Leerzeilen um vier Leerzeichen eingerückt.

## 1.2.7

- Package-Abschluss sperrt neue LSP-Anfragen; eigene Callbackbroker und gehaltenes Callbackmodul schützen noch ausstehende Rückrufe. Package-Austausch nach Code Insight erfordert IDE-Neustart.
- Eigene Logcallbacks werden beim Abschluss gezielt entfernt; reentranter Runtime-Stop und fehlgeschlagener Server-Drain geben den Server nicht voreilig frei.
- Unicode in DFM-/FMX-Stringliteralen wird vor dem Designer-Rückwechsel nativ normalisiert; der PAS-Schutz vergleicht echte Inhalte statt des gemeinsamen Modified-Flags.

- Code Insight verwendet eigene Callback-Empfänger pro Anfrage; wiederverwendete IDs, Providerwechsel und verspätete Antworten verfälschen keine spätere Anfrage.
- Höchstens 256 noch nicht abgeschlossene Callback-Empfänger; weitere Anfragen werden vor dem Provideraufruf mit einer Erklärung abgewiesen.
- Ein reiner Help-Insight-Marker „HTML“ gilt als nicht verfügbar; tatsächlicher HTML-Inhalt bleibt erhalten.
- DFM-/FMX-Textmodus verwendet den nativen OTA-Wechsel und bestätigt Erfolg erst bei vorhandenem Quelltexteditor; auch ungespeicherte Formularnamen werden aufgelöst.
- Formulartext-Schreiben verwendet denselben nativen Pfad; save=false erhält den Editorpuffer ohne Datenträger-Fallback.
- Native Formularwechsel werden außerhalb des IDE-Hauptthreads begrenzt abgewartet; parallele Anfragen teilen eine Umschaltung.
- Noch nicht gespeicherte oder geänderte PAS-Units blockieren den ersetzenden Textmoduswechsel vorab; Rückwechsel zum Designer unterstützt.
- Aktive modale VCL-Dialoge auslesen, Buttons gezielt klicken oder Form.ModalResult setzen; kurzlebige Einmal-Tokens prüfen Identität, Titel und Dialogtext.
- DAI-Freigaben, native WinAPI-Dialoge und Eingabefeldtexte bleiben ausgeschlossen; Aktionen verlangen IDE-Bearbeitungs- und Ausführungsrechte.
- IDE-Builds verwenden den dokumentierten Wait=False-Parameter und warten bei Erfolg nicht auf OK; tatsächliches Ergebnis bleibt synchron.
- Nicht lesbare String-Eigenschaften im Designer melden value_available=false, anstatt einen leeren Wert vorzutäuschen.
- Native Code-Insight-Regressionen für Win32/Win64 sowie Live-IDE-Tests für Quellen, Editor, Projektverwaltung, Haltepunkte, Exception und Debuggersteuerung ergänzt.

## 1.2.6

- „Server starten“ verwendet unmittelbar die Port-/Token-Eingaben der geöffneten Optionsseite; dauerhaftes Speichern bleibt separat.
- Laufender Server hält eine unveränderliche Port-/Token-Konfiguration; spätere Drafts oder Settings-Zuweisungen ändern keine aktive Authentifizierung.
- Optionsstatus und ide_status melden den tatsächlich gebundenen Port; configured_port zeigt den übernommenen Wert.
- Übernehmen vergleicht Port und Token und startet bei Änderungen unter derselben Instanzsperre neu; Stop/Bindefehler räumen die Laufzeitwerte auf.
- Gemeinsame Validierung für Start und Speichern; ungültige Eingaben schließen den Optionsdialog beim Speichern nicht.
- Wechsel des Berechtigungsbereichs lädt ausschließlich Berechtigungen und erhält ungespeicherte Servereingaben.
- Hauptthread-Stopp arbeitet wartende OTA-Synchronize-Aufrufe über Thread.WaitFor ab; Reentrancyguard schützt während des Indy-Shutdowns.
- Native Regressionen prüfen den tatsächlichen VCL-Optionsframe und HTTP-Server mit isolierten Abhängigkeiten unter Win32/Win64.

## 1.2.5

- 18 längere Text-/JSON-Vorlagen als native Delphi-Multiline-Strings mit explizitem TEXTBLOCK CRLF; dynamische Werte über Format.
- Skill, Quellvorlagen, Dialogtexte und serialisierte MCP-Werkzeugdefinitionen bleiben unverändert; Prüfer versteht Textblöcke.
- Statische Versionsprüfung prüft optionale Datei-/Produktversionsressourcen nur bei aktivierter VerInfo_IncludeVerInfo-Einstellung.
- DAI-Skill heißt künftig dai-delphi-ide; Verzeichnis und YAML-Name tragen die Herkunft, vorgeschriebene Einstiegsdatei bleibt SKILL.md.
- Native Skillmigration für beide alten delphi-ide-Pfade unter USERPROFILE/APPDATA, mit Besitzmarkern, Sicherungen und Konfliktprüfung.
- MigrateSkillFiles aktualisiert ausschließlich Skills; vorhandene Clientkonfigurationen und Settings bleiben unverändert.
- Status und Deregistrierung erkennen alte und neue eigene Skills. Fremde Inhalte bleiben erhalten.
- Eigene Verwaltungs-/Sicherungs-/Hilfsdateien tragen weiterhin dai/DAI; vorgeschriebene gemeinsame Clientdateinamen bleiben kompatibel.
- Native Registrierungstests um Migration, Idempotenz, Fremdkollisionen, schreibgeschützte Altdaten und unveränderte Konfigurationen erweitert.

## 1.2.4

- interfaces_only mit Standard true in source_search, file_read und reference_file_read; Pascal-Units enden in der Antwort vor implementation.
- Gemeinsamer lexikalischer Filter berücksichtigt Kommentare, Direktiven, escaped identifiers, Unicode und Delphi-Multiline-Strings; kein Präprozessor.
- Vollständiger Inhaltshash bleibt erhalten; Interfaceansicht, Zeichenlimit und vollständiger Inhalt werden ausdrücklich unterschieden.
- Vor Ganzdatei-Schreibzugriffen auf .pas Strukturprüfung für Unit-Kopf, interface, implementation und end., vor Editor-/Datenträgermutationen.
- IDE-Diagnosen nennen IOTAModuleErrors.GetErrors und unbekannte Aktualität; keine unbelegte Validierung vorgeschlagenen Texts über LSP.
- IDE-Skill erklärt Interface-/Volltextwahl, vollständigen Schreibinhalt und Diagnosegrenzen; nativ erzeugt, validiert und mit Backup aktualisiert.
- Native Filter-/Struktur-/Editorregressionen und vollständige Win32-/Win64-Builds ohne neue GetIt-Abhängigkeit.

## 1.2.3

- Native ReadOnly-Quelltextsuche in Projekt, Projektgruppe, Delphi-/ToolsAPI-/Samples-/GetIt-Referenzen mit Zeile, Spalte, Editorpuffervorrang und Grenzen.
- Referenzpfade mit explizitem ToolsAPI-Eintrag und aufgelösten BDS-/GetIt-/Samples-Aliasen; Schreibschutz gilt auch für im Editor geöffnete Referenzdateien.
- Schreibschutz-Vorprüfungen für Projekt-/Gruppenspeichern, Entfernen und IDE-Builds einschließlich Begleitdateien, Abhängigkeiten und Reparse-Schreibpfaden.
- Dateimuster der Quellsuche verwenden einen begrenzten eigenen Globmatcher für `*` und `?`, ohne System.Masks-Backtracking.
- Generierter IDE-Skill erklärt Quellsuche, tatsächliche Deklarationen, ReadOnly-Grenzen und Projektanlage über die OTA.
- project_create unterstützt save=false; VCL-Projekte erhalten ihr Hauptformular über den Projektcallback der IDE.
- Lesende IDE-/Debuggee-Fensterinspektion über WinAPI und VCL-Metadaten, ohne Anlegen von Handles oder Debuggee-Fortsetzung.
- Editor-Readback akzeptiert genau ein von der IDE ergänztes CRLF; Rückgabehash und Zeilenenden stammen aus dem tatsächlichen Puffer.
- Native Regressionstests für Quellsuche, Pfadaliasauflösung, Editor-Readback und Fensterinspektion; Package-Builds für Win32 und Win64.

## 1.2.2

- Win32 und Win64 im Package-Projekt aktiviert; vollständiger Release-Build für beide Delphi-IDE-Architekturen. Build prüft PE-Architektur und DLL-/EXE-Typ.
- Eigene Delphi-Sperre für genau einen aktiven MCP-Server je Windowsbenutzer, unabhängig von IDE-Architektur, Delphi-Version und Port. Die erste erfolgreiche Serverinstanz übernimmt.
- Stoppen und Prozessende geben die Sperre frei; fehlgeschlagener Start erst nach abgeschlossener Bereinigung. Keine automatische Übernahme durch wartende IDEs.
- Manuelle Start-/Stop-Schaltflächen in den DAI-Optionen, ohne gespeicherte Einstellungen zu ändern. ide_status meldet IDE-Architektur, Prozess, EXE, BPL und passenden Package-Schlüssel.
- Autostart gilt nur beim IDE-Start; Übernehmen der Optionen bewahrt manuelles Starten/Stoppen. Portänderungen am laufenden Server behalten die Instanzsperre während des Neustarts.
- Native Instanztests einschließlich getrennten Win32-/Win64-Prozessen und Prozessabbruch; HTTP-Tests prüfen Übernahme und Freigabe nach Bindfehlern.

## 1.2.1

- Eigene Delphi-Sitzungsverwaltung mit 30 Minuten Inaktivitätsfrist, monotoner Zeitmessung und gezieltem Aufräumen. Laufende Anfragen bleiben geschützt.
- Das Limit von 1.024 Sitzungen weist neue Initialisierungen mit HTTP 503 ab, statt alle bestehenden Sitzungen zu löschen.
- Klassische MCP-Sitzungen können mit authentifiziertem HTTP DELETE beendet werden; die native stdio-Brücke beendet ihre Sitzung beim Schließen der Eingabe.
- Native Sessiontests und HTTP-Lebenszyklustests ergänzt; statische Prüfung schützt die dokumentierten Standardpakete vor zusätzlichen GetIt-Abhängigkeiten.

## 1.2.0

- KI-Client-Registrierung in Delphi für Codex, Claude Code, Claude Desktop, Gemini CLI / Code Assist, Hermes, LM Studio und OpenClaw ergänzt; Eigent und Gemini Desktop mit geprüften manuellen Hinweisen.
- Native Delphi-stdio-Brücke für Claude Desktop; HTTP mit Bearer-Token und verwalteter Session.
- Sicherungen, private Windows-Rechte, gezielte JSON-/JSON5-/YAML-Änderungen und Besitzprüfung vor Aktualisierung oder Deregistrierung.
- Codex berücksichtigt CODEX_HOME; Skill enthält YAML-Metadaten und aktuelle Arbeitsanweisungen. Fremde Skills bleiben erhalten.
- Formdesigner-Inspektion/Anzeige, aktuelle ungespeicherte DFM-/FMX-Inhalte, Quellhaltepunkte und Debugger-Steuerung über OpenToolsAPI.
- Aktives Projekt und Projektgruppen-Dateizugriff korrigiert; sicherer Umgang mit Projektmodulen, Editor-Hashkonflikten und save=false.
- HTTP-Origin-, Session-, JSON-RPC- und Projektberechtigungsprüfung korrigiert; moderner und klassischer MCP-Verbindungsablauf geprüft.
- Reproduzierbare native Registrierungs- und Protokolltests sowie Test der kompilierten Delphi-Brücke.

## 1.1.16

- Hinweis am unteren Ende des DAI-Options-Frames ergänzt, dass die Codex-App nach Änderungen an Port oder Bearer-Token sowie nach dem Registrieren oder Deregistrieren neu gestartet werden muss
- Hinweis in die dynamische Frame-Höhe einbezogen, damit die IDE-eigene ScrollBox ihn vollständig anzeigt

## 1.1.15

- dynamisch geladene WinAPI-Funktionen werden direkt den typisierten Codepointer-Variablen zugewiesen
- unzulässige Schreibzugriffe über `Pointer(LQueryFullProcessImageNameW)` und `Pointer(LGetExtendedTcpTable)` entfernt
- statische Prüfung ergänzt, die linkseitige Pointer-Casts bei `GetProcAddress` für diese Funktionsvariablen zurückweist

## 1.1.14

- Indy akzeptiert das Autorisierungsschema `Bearer` nun über `OnParseAuthentication`, bevor unbekannte Schemata verworfen werden
- Bearer-Schema wird case-insensitiv, der eigentliche Token weiterhin als case-sensitiver undurchsichtiger Wert geprüft
- Codex-Konfiguration und persönlicher Skill werden aus `%USERPROFILE%` statt aus `TPath.GetHomePath` abgeleitet
- beim Registrieren und Deregistrieren werden ausschließlich von DAI markierte Altdateien unter `%APPDATA%` sicher bereinigt

## 1.1.13

- alle Synchronisationszugriffe von `TMonitor.Enter/Exit` auf `System.TMonitor.Enter/Exit` umgestellt
- Namenskollision mit `Vcl.Forms.TMonitor`, das die Bildschirmdarstellung beschreibt, zuverlässig ausgeschlossen
- statische Prüfung ergänzt, die unqualifizierte `TMonitor`-Aufrufe in Pascal-Sourcen und im Package zurückweist

## 1.1.12

- Standardport `7331` direkt neben dem Portfeld im Options-Frame ausgewiesen
- Bearer-Token-Eingabefeld von 500 auf 330 Pixel verkürzt und daneben die Schaltfläche `Token erzeugen` ergänzt
- vorhandene GUID-basierte Token-Erzeugung aus `TDAISettings` für den Options-Frame öffentlich bereitgestellt
- Hinweis ergänzt, dass eine vorhandene Codex-Registrierung nach einem Tokenwechsel über `Registrieren` aktualisiert werden muss

## 1.1.11

- bei einem belegten MCP-Port wird der Listener-Besitzer über `GetExtendedTcpTable` aus `iphlpapi.dll` ermittelt
- die Fehlermeldung nennt die PID und, soweit über `QueryFullProcessImageNameW` lesbar, den Prozessnamen
- gehört der Listener zur aktuellen `bds.exe`, weist DAI ausdrücklich darauf hin, dass die TCP-Tabelle kein einzelnes BPL oder IDE-Plugin zuordnen kann
- die Listener-Ermittlung ist rein diagnostisch und darf einen fehlgeschlagenen Serverstart nicht selbst mit einer weiteren Exception überlagern

## 1.1.10

- eigene `TScrollBox` aus dem DAI-Options-Frame entfernt; der von der Delphi-IDE bereitgestellte scrollbare Options-Host übernimmt das Scrollen
- alle dynamisch erzeugten Steuerelemente liegen nun direkt auf `TDAIOptionsFrame`
- der Frame verwendet am Ende von `BuildControls` `Align := alTop` und `Height := LTop`, damit der IDE-Dialog seine Inhaltsgröße korrekt bestimmen kann
- doppelte vertikale Scrollbar beseitigt und Mausrad-Scrollen über das Standardverhalten des IDE-Einstellungsdialogs ermöglicht

## 1.1.9

- Zugriff auf den bereits von Delphi 13 verwendeten Code-Insight-/LSP-Provider über die öffentliche OpenToolsAPI ergänzt
- fünf neue read-only MCP-Werkzeuge: `code_insight_status`, `code_definition`, `code_hover`, `file_diagnostics` und `project_context`
- `code_definition` verwendet `IOTAAsyncCodeInsightManager290.AsyncGotoDefinitionEx`, sofern verfügbar, sonst die kompatible Basisfunktion
- `code_hover` setzt den zur Datei gehörenden `IOTAEditView` als Query-Kontext und stellt den ursprünglichen IDE-Zustand anschließend wieder her
- asynchrone Code-Insight-Anfragen werden serialisiert, zeitlich begrenzt und bei Timeout über `AsyncOperationCanceled` abgebrochen
- `file_diagnostics` liest die von Error Insight bereitgestellten Fehler, Warnungen und Hinweise über `IOTAModuleErrors`
- `project_context` liefert aktive Plattform, Konfiguration, Framework, vollständige Projektdateiliste und ausgewertete DCC-Suchpfade/-Defines
- Analyse der verwendeten Delphi-13-OpenToolsAPI in `OPENTOOLSAPI_CODE_INSIGHT.md` dokumentiert

## 1.1.8

- ein belegter MCP-Port löst während der Package-Registrierung keine ungefangene `EIdCouldNotBindSocket` mehr aus
- fehlgeschlagene Bind- und Startvorgänge lassen das Package geladen und werden als Serverstatus sowie im IDE-Meldungsfenster ausgegeben
- automatischer Portwechsel bleibt bewusst ausgeschlossen, damit die Codex-Konfiguration nicht unbemerkt auf eine andere IDE zeigt
- DAI-Optionsseite zeigt den aktuellen Serverstatus und meldet Startfehler beim Übernehmen der Einstellungen
- Logging ist gegen Fehler von `IOTAMessageServices` abgesichert und fällt auf `OutputDebugString` zurück

## 1.1.7

- minimale DFM-Ressource für `TDAIOptionsFrame` ergänzt; `TCustomFrame.Create` kann den Options-Frame damit über `INTAAddInOptions` laden
- `{$R *.dfm}` in `h5u.DAI.Options.Frame.pas` ergänzt
- DPROJ-Metadaten des Frames um `Form`, `FormType=dfm` und `DesignClass=TFrame` ergänzt
- statische Prüfung erkennt künftig von `TFrame` abgeleitete Klassen ohne passende DFM-Ressource oder ohne DPROJ-Frame-Metadaten

## 1.1.6

- vorhandenes einheitliches CRLF beziehungsweise LF wird beim Schreiben beibehalten; eine pauschale Konvertierung des Projektbestands findet nicht statt
- gemischte Zeilenenden und alleinstehendes CR werden auf das vorhandene Format normalisiert; ohne eindeutige Vorgabe dient CRLF als Windows-/Delphi-Fallback
- tatsächliche Tabulatorzeichen werden in Pascal-Sourcen (`.pas`, `.dpr`, `.dpk`, `.inc`) beim Schreiben durch zwei Leerzeichen ersetzt
- die statische Prüfung weist gemischte Zeilenenden, alleinstehendes CR und Tabulatoren in den ausgelieferten Pascal-Sourcen zurück

## 1.1.5

- PAS-Dateien des DAI-Pakets werden als UTF-8 mit BOM ausgeliefert; bestehende Zeilenenden werden dabei nicht verändert
- neue, direkt auf dem Datenträger erzeugte `.pas`-Dateien verwenden standardmäßig UTF-8 mit BOM
- vorhandene geschlossene `.pas`-Dateien behalten ANSI beziehungsweise UTF-8 mit BOM; ANSI wird nur bei nicht darstellbaren Zeichen auf UTF-8 mit BOM angehoben
- bestehende Zeilenenden werden bei vollständigen Dateiänderungen beibehalten, statt projektweit auf LF oder CRLF normalisiert zu werden
- DFM-Dateien werden niemals nach der PAS-Regel direkt gespeichert, sondern ausschließlich über den IDE-Textpuffer; Delphi entscheidet beim Speichern selbst zwischen ANSI und UTF-8
- `file_read` und `file_write` melden die erkannte beziehungsweise verwendete Codierung und Art des Zeilenumbruchs

## 1.1.4

- die vom Benutzer in Delphi 13 bestätigten Compilerfixes übernommen: `Vcl.Graphics` für `fsBold`, gültige `TStreamReader.Create`-Überladung und direkter `nil`-Vergleich für `TDAIOTA.MainProjectGroup`
- unbenutzten privaten Setter `SetCustomReadDirectories` entfernt
- unbenutzte Variablen in `TDAIIDENotifier.FileNotification` entfernt
- drei vom Compiler beanstandete, vor der tatsächlichen Rückgabe überschriebene `Result`-Initialisierungen entfernt
- veraltete statische `TCharacter`-Aufrufe durch `TCharHelper`-Aufrufe ersetzt
- Zeilenlänge und Deklarationsformatierung weiterhin auf maximal 180 Zeichen geprüft

## 1.1.3

- Pascal-Quellcode auf eine maximale Zeilenlänge von 180 Zeichen neu formatiert
- Property-Deklarationen und Methodensignaturen bleiben bis einschließlich 180 Zeichen in einer Zeile
- längere Funktionssignaturen werden möglichst spät, bevorzugt vor dem Rückgabetyp oder am letzten passenden Parametertrenner, umgebrochen
- fehlende `initialization`-Abschnitte vor `finalization` in `h5u.DAI.UI`, `h5u.DAI.Options.Page` und `h5u.DAI.Runtime` ergänzt
- statische Prüfung erkennt künftig unnötig früh umgebrochene Deklarationen und `finalization` ohne vorheriges `initialization`

## 1.1.2

- `EFOpenError` und `EFCreateError` aus dem DAI-Quellcode entfernt. `EFileStreamError.Create(PResStringRec, string)` verdeckt mangels `overload` insbesondere `Exception.Create(string)`.
- Eigene Ausnahmen `EDAIFileNotFound`, `EDAIFileAlreadyExists` und `EDAIExecutableNotFound` ergänzt; sie deklarieren keinen Konstruktor und erben daher `Exception.Create` sowie `Exception.CreateFmt` unverändert.
- Statische Prüfung erkennt künftig die nicht vorhandenen Typen `EFileNotFoundException`/`EFileExistsException` und verhindert im DAI-Code die ungeeigneten RTL-Typen `EFOpenError`/`EFCreateError`.

## 1.1.1

- vom Benutzer korrigierte `uses`-Listen und Win32-Projektdatei übernommen
- fehlende Unit `h5u.DAI.OTA.Creators.pas` ergänzt und in DPK/DPROJ eingebunden
- `TDAIModuleCreator`, `TDAIProjectCreator`, `TDAIProjectKind`, `pkConsole` und `pkVCL` vollständig implementiert
- nicht vorhandene `EFileExistsException` und `EFileNotFoundException` entfernt
- `EFCreateError` für Erstellkollisionen und `EFOpenError` für nicht auffindbare beziehungsweise nicht zu öffnende Dateien verwendet
- sprachabhängigen Projektverzeichnisvorschlag um die ermittelte Studio-Version ergänzt
- statischen Prüfer um ungültige Delphi-Typen, fehlende DAI-Typen und Creator-Referenzen erweitert
- Versionsangaben auf 1.1.1 aktualisiert

## 1.1.0

- Projekt und Package in `DAI` umbenannt
- Anzeigename `Delphi AI`
- alle Pascal-Dateien auf den Namespace-Präfix `h5u.` und punktgetrennte Unterfunktionen umgestellt
- fünfstufige, kategorisierte Berechtigungsabfrage mit `TTaskDialog`
- Verification-Checkbox zur Übernahme auf niedrigere Erlaubnisstufen
- Session-Trennung nach Projekt und Codex-`threadId`
- Projektberechtigungen über die DAI-Optionsseite und `.dai.permissions.json`
- zusätzliche Sicherheitsabfrage vor potenziell verdrängenden Projektoperationen
- sprachabhängiger Projektverzeichnisvorschlag für Englisch, Deutsch, Italienisch und Japanisch
- direkte MCP-Werkzeuge für `MSBuild.exe` und `%BDS%\bin\dcc32.exe`
- maximale Pascal-Zeilenlänge auf 180 Zeichen festgelegt
