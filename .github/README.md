# DAI – Delphi AI (MCP-Server für Delphi-IDE)

**Home:** <https://geheimniswelten.github.io/#dai>

**Download:** ~~<https://github.com/geheimniswelten/DAI/releases>~~

**Clients:** Codex, Claude Code (CLI / VS Code), Claude Desktop, Eigent, Gemini CLI / Code Assist, ~~Gemini Desktop~~, Hermes, LM Studio and OpenClaw
<details>
  <summary><b>Client-List</b></summary>

  | Client                    | DAI connection    | Setup/Register |
  |---------------------------|-------------------|----------------|
  | Codex App / CLI / IDE     | **STDIO**         | via DAI        |
  | Claude Code CLI / VS Code | HTTP              | via DAI        |
  | Claude Desktop            | **STDIO**         | via DAI        |
  | Gemini CLI / Code Assist, VS-Code-AgentMode   | HTTP | via DAI |
  | Hermes                    | HTTP              | via DAI        |
  | LM Studio                 | HTTP              | via DAI        |
  | OpenClaw                  | HTTP              | via DAI        |
  | Eigent                    | HTTP or **STDIO** | manually via its MCP settings |
  | Gemini Desktop / Consumer | -                 | **not implemented** |
</details>

## Install

**Binary release**
* Extract the entire ZIP into its final directory. `Register-DAI.cmd` opens `DelphiRegisterHelper.exe` with the included BPLs.
* Select the Delphi version, IDE architecture and profile, then click **Registrieren**, **Aktualisieren** or **Deregistrieren**.
* Keep each BPL next to its bridge in the included `Win32` or `Win64` directory.

**Script**
* compile and register (Delphi 11 ➔ 13)
* `Build+Register.cmd` opens the PowerShell menu. **B** builds all installed Delphi 11–13 IDEs. **A** also registers them in BDS, **N** builds and registers only the newest, and **R** opens DelphiRegisterHelper for manual profile selection.
* A successful Release build writes `dist/DAI-<version>.zip` with the IDE packages and bridges built in that run.

**Manual**
* open in Delphi and "install" the package
* .\\Projects\\DAIProjectGroup.groupproj

**only Register**
* copy the matching package from `Build/_Win32/DAI???.bpl` or `Build/_Win64/DAI???.bpl` (architecture of the IDE)
* copy `DAI.McpBridge.exe` from the same output directory alongside the BPL (broker, STDIO bridge, and `dai_start`)
* register the BPL in `HKCU\Software\Embarcadero\BDS\<IDE version>\Known Packages` or `Known Packages x64`
* Delphi 11 / 12 / 13 use IDE registry versions `22.0` / `23.0` / `37.0`; only register Win64 when that IDE is installed

**the last step**
* check if the port is free
* define authentication/bearer token (arbitrary text)
* basic permissions?
* and now just register with the AI ​​clients
 
---

<details>
  <summary><b>[EN] English</b></summary>

  - **Manage the Delphi-IDE and create, modify or debug your Applications with AI**
  - Tested with Delphi 11 and 13
  - Search source code (read-only): OpenToolsAPI, Delphi sources (RTL/VCL/FMX), demos, installed GetIt packages (user and shared repositories), and optional additional directories
  - Local SQLite declaration indexes for Delphi/ToolsAPI, GetIt, the project and project group
  - DAI user interface in English, German, French or Japanese, following the IDE language
  - Optional shared Windows port reservations for multiple users and participating applications
    <details>
      <summary><b>Details</b></summary>

      | Function group | Tools | Functions |
      |---|---:|---|
      | Reference sources | 3 | List Delphi, demo and user/shared GetIt paths; list and read reference files |
      | File lists and search | 4 | List project/directory files; search names and contents, including RegEx |
      | Search indexes and symbols | 5 | Create, update and delete local Delphi/ToolsAPI, GetIt, project and group indexes; search declarations and run read-only SQL queries |
      | Files and editor | 10 | List loaded files and read the active editor context. Read, edit, write, open and activate files. Close an editor tab, unload files or projects, and remove files from projects |
      | Projects and project group | 7 | Create, open, activate, save and remove projects; read type/framework, active configuration/platform, package status, build context and index availability |
      | Unit and form creation | 2 | Create units and VCL form units |
      | Form designer | 11 | Open designer/form text; search, select, create and delete components; read/change properties; move, resize and change parents; list palette components |
      | Code Insight | 4 | Query provider status, symbol definitions, symbol help and diagnostics |
      | IDE images | 1 | Find component and IDE action icons by name and read them as PNG |
      | IDE AI status | 1 | List registered OTA AI providers and their enabled chat/instruction capabilities; no model request |
      | IDE status and control | 2 | Read status; control IDE windows and close the IDE |
      | Windows and dialogs | 8 | Inspect IDE and local application windows; invoke native buttons; send targeted or system-wide keyboard shortcuts |
      | Logs and messages | 4 | Read compiler/debugger logs; display messages, input dialogs and hints |
      | Project options | 4 | Read configurations, platforms and option values; set or remove values |
      | Project resources | 4 | Manage project resources such as additional EXE icons with `project_resources_list`, `project_resource_add`, `project_resource_update`, `project_resource_remove` |
      | Project extensions | 2 | Discover and call tools supplied by the loaded project |
      | Find and open options | 2 | Find and open IDE/project options; navigate and focus fields, including through IDE Insight |
      | Packages | 3 | Install and uninstall built packages; check installation status |
      | Compilation | 4 | Compile projects and the project group; run MSBuild and DCC32 |
      | Execution | 2 | Run projects with or without the debugger; stop execution |
      | Debugger control and overview | 7 | Read status, threads and stack; list, load and attach processes locally or remotely; pause, resume, step and detach |
      | Debugger expressions | 5 | Read, evaluate and modify cursor expressions; query results and invoke native watch/inspector actions |
      | Breakpoints | 3 | List, set, update and remove breakpoints |
      | Client and skill registration | 6 | Configure, inspect and remove MCP client connections and the Codex skill |

      **104 IDE tools.** The broker adds `dai_instances_list`, `dai_target_tools`, and `dai_ide_start`.
      Indexes are built locally without AI calls, only on explicit request. Indexed sources may have changed; read the current source before using a result.

      **Additional `dai_start` helper (3 tools):** `delphi_status`, `delphi_start`, `delphi_stop` check, start and normally close Delphi, even when DAI is unavailable. Force termination requires an explicit request.

      [Detailed documentation](../README.md)

    </details>
</details>

---

<details open>
  <summary><b>[DE] Deutsch</b></summary>

  - **Verwalte die Delphi-IDE und erstelle, bearbeite oder debugge deine Anwendungen mit der KI**
  - Delphi 11 und 13 getestet
  - Quelltexte durchsuchen (read-only): OpenToolsAPI, Delphi-Sourcen (RTL/VCL/FMX), Demos, installierte GetIt-Pakete (Benutzer- und globale Repositories) und zusätzliche Verzeichnisse
  - Lokale SQLite-Deklarationsindizes für Delphi/ToolsAPI, GetIt, Projekt und Projektgruppe
  - DAI-Oberfläche auf Deutsch, Englisch, Französisch oder Japanisch, entsprechend der IDE-Sprache
  - Optionale gemeinsame Windows-Portreservierung für mehrere Benutzer und beteiligte Anwendungen
    <details>
      <summary><b>Details</b></summary>

      | Funktionsgruppe | Tools | Funktionen |
      |---|---:|---|
      | Referenzquellen | 3 | Delphi-, Demo-, Benutzer-/globale GetIt-Pfade sowie Referenzdateien auflisten und lesen |
      | Dateilisten und Suche | 4 | Projekt-/Verzeichnisdateien auflisten; Namen und Inhalte suchen, auch mit RegEx |
      | Suchindizes und Symbole | 5 | Lokale Delphi-/ToolsAPI-, GetIt-, Projekt- und Gruppenindizes erstellen, aktualisieren und löschen; Deklarationen suchen und lesende SQL-Abfragen ausführen |
      | Dateien und Editor | 10 | Geladene Dateien auflisten und aktiven Editor-Kontext lesen. Dateien lesen, bearbeiten, schreiben, öffnen und aktivieren. Editor-Tabs schließen, Dateien oder Projekte entladen und Dateien aus Projekten entfernen |
      | Projekte und Projektgruppe | 7 | Projekte erstellen, öffnen, aktivieren, speichern und entfernen; Typ/Framework, aktive Config/Plattform, Package-Status, Buildkontext und Indexverfügbarkeit lesen |
      | Units und Formulare erstellen | 2 | Neue Units und VCL-Formular-Units erstellen |
      | Formdesigner | 11 | Designer/Formulartext öffnen; Komponenten suchen, auswählen, erstellen und löschen; Properties lesen/ändern; Position, Größe und Parent ändern; Komponentenpalette auslesen |
      | Code Insight | 4 | Providerstatus, Symboldefinitionen, Symbolhilfe und Diagnosen abfragen |
      | IDE-Bilder | 1 | Komponenten- und IDE-Aktionsicons nach Namen suchen und als PNG auslesen |
      | IDE-KI-Status | 1 | Registrierte OTA-KI-Provider und deren aktivierte Chat-/Instruction-Funktionen abfragen; kein Modellaufruf |
      | IDE-Status und Steuerung | 2 | Status abfragen; IDE-Fenster steuern und IDE schließen |
      | Fenster und Dialoge | 8 | IDE- und lokale Anwendungsfenster untersuchen; native Buttons bedienen; Tasten gezielt oder systemweit senden |
      | Logs und Meldungen | 4 | Compiler-/Debuggerlogs lesen; Meldungen, Eingabedialoge und Hinweise anzeigen |
      | Projektoptionen | 4 | Konfigurationen, Plattformen und Optionswerte lesen; Werte setzen oder entfernen |
      | Projektressourcen | 4 | Projektressourcen wie zusätzliche EXE-Icons verwalten mit `project_resources_list`, `project_resource_add`, `project_resource_update`, `project_resource_remove` |
      | Projekterweiterungen | 2 | Werkzeuge des geladenen Projekts entdecken und aufrufen |
      | Optionen suchen und öffnen | 2 | IDE-/Projektoptionen suchen und öffnen; Navigation und Feldfokus, auch über IDE Insight |
      | Packages | 3 | Bereits gebaute Packages installieren, deinstallieren und Installationsstatus prüfen |
      | Kompilieren | 4 | Projekte und Projektgruppe kompilieren; MSBuild und DCC32 ausführen |
      | Ausführen | 2 | Projekte mit oder ohne Debugger starten und stoppen |
      | Debuggersteuerung und Übersicht | 7 | Status, Threads und Stack lesen; Prozesse lokal/remote auflisten, laden und verbinden; pausieren, fortsetzen, Schritte und Detach |
      | Debugger-Ausdrücke | 5 | Cursorausdrücke lesen, auswerten und ändern; Ergebnisstatus und native Watch-/Inspektoraktionen |
      | Haltepunkte | 3 | Haltepunkte auflisten, setzen, aktualisieren und entfernen |
      | Client- und Skillregistrierung | 6 | MCP-Clientanbindungen und Codex-Skill einrichten, prüfen und entfernen |

      **104 IDE-Werkzeuge.** Der Broker ergänzt `dai_instances_list`, `dai_target_tools` und `dai_ide_start`.
      Indizes werden lokal ohne KI-Aufruf und nur auf ausdrückliche Anforderung aufgebaut. Indizierte Quellen können inzwischen geändert sein; vor Verwendung den aktuellen Quelltext lesen.

      **Zusätzlicher Starthelfer `dai_start` (3 Werkzeuge):** `delphi_status`, `delphi_start`, `delphi_stop` prüfen, starten und schließen Delphi regulär, auch bei unerreichbarem DAI. Hartes Beenden erfordert einen ausdrücklichen Auftrag.

      [Ausführliche Dokumentation](../README.md)

    </details>
</details>

---

![button](Button.png)

![button](Menu.png)

![options](Options.png)
