unit h5u.DAI.MCP.Catalog;

{$IF CompilerVersion >= 36.0}  // Delphi 12+
{$TEXTBLOCK CRLF JSON}
{$IFEND}

interface

uses
  System.JSON;

type
  TDAIMCPCatalog = class sealed
  public
    class function ListTools: TJSONArray; static;
    class function ServerInstructions: string; static;
  end;

implementation

uses
  System.SysUtils;

function JsonObjectFromText(const AText: string): TJSONObject;
var
  LValue: TJSONValue;
begin
  LValue := TJSONObject.ParseJSONValue(AText);
  if not (LValue is TJSONObject) then
  begin
    LValue.Free;
    raise EConvertError.Create('Ungültiges internes JSON-Schema.');
  end;
  Result := TJSONObject(LValue);
end;

procedure AddTool(const ATools: TJSONArray; const AName: string; const ADescription: string; const ASchema: string; const AReadOnly: Boolean);
var
  LAnnotations: TJSONObject;
  LTool: TJSONObject;
begin
  LTool := TJSONObject.Create;
  LTool.AddPair('name', AName);
  LTool.AddPair('description', ADescription);
  LTool.AddPair('inputSchema', JsonObjectFromText(ASchema));
  LAnnotations := TJSONObject.Create;
  LAnnotations.AddPair('readOnlyHint', TJSONBool.Create(AReadOnly));
  LTool.AddPair('annotations', LAnnotations);
  ATools.AddElement(LTool);
end;

class function TDAIMCPCatalog.ServerInstructions: string;
begin
  Result :=
    'DAI (Delphi AI) steuert die aktuell geöffnete Delphi-IDE. Bei Anfragen zu Delphi oder zur Delphi-IDE die DAI-Werkzeuge berücksichtigen. ' +
    'Projektspezifische Zusatzwerkzeuge mit project_tools_list entdecken und über project_tool_call aufrufen. ' +
    'editor_context liefert aktive Datei und Cursor, optional Auswahl, Kontextzeilen und vollständige Pascal-Blöcke. ' +
    'Schreibende Zusatzwerkzeuge erfordern zusätzlich Projektschreibrechte. ' +
    'Die Hinweise der jeweiligen Erweiterung beachten. Diese Werkzeuge gehören zum ausgewählten geladenen Projekt. ' +
    'Vor Änderungen an DPROJ, DPR, DPK, PAS, INC, SQL, DFM, FMX, GROUPPROJ, BDSGROUP und BPG immer DAI-Erreichbarkeit und ' +
    'geladenen IDE-Zustand prüfen, unabhängig vom Repository. ' +
    'Andere Dateitypen wie CMD, PS1 oder TXT einbeziehen, wenn sie mit einem Delphi-Projekt zusammenhängen oder als in Delphi geladen bekannt sind. ' +
    'Vor Skriptläufen die möglichen Schreibziele prüfen; können solche Dateien erzeugt, geändert, umbenannt oder gelöscht ' +
    'werden, vorab denselben IDE-Abgleich für die betroffenen Dateien durchführen. ' +
    'Externe Skripte dürfen den Schutz geladener IDE-Puffer nicht umgehen. ' +
    'Reine Windows-, Dateisystem- oder Skriptdiagnosen ohne solche Schreibaktionen erfordern keine vorsorgliche DAI-Abfrage; eine Delphi-Fehlermeldung allein ist kein Anlass. ' +
    'ide_status, open_files_list und projects_list abgleichen; bei mehreren erreichbaren IDEs alle betroffenen Instanzen berücksichtigen. ' +
    'Kein sichtbarer Editor-Tab bedeutet nicht ungeladen. Geladene Projektgruppen umfassen GROUPPROJ/BDSGROUP/BPG, ' +
    'geladene Projekte ihre DPROJ sowie DPR/DPK, auch ohne Editor-Tab. Zu einem geladenen Formularmodul gehören PAS und DFM/FMX gemeinsam, in beide Richtungen. ' +
    'Andere Projektmitglieder sind nicht allein wegen ihrer Projektzugehörigkeit geladen; Projektdateiliste und geladene Module unterscheiden. ' +
    'Geladene Dateien möglichst über DAI/ToolsAPI im IDE-Zustand bearbeiten; ungespeicherte IDE-Puffer sind maßgeblich. ' +
    'Geladene DPR/DPK bei Bedarf mit file_open im IDE-Codeeditor öffnen und den aktuellen Puffer bearbeiten. ' +
    'editor_tab_close schließt die Editoransicht. file_close entlädt Dateien, Projekte oder Projektgruppen. ' +
    'Vor Textänderungen den vollständigen aktuellen Inhalt mit file_read (interfaces_only: false, maximum_characters: 0) lesen. ' +
    'Textänderungen mit vollständigem Inhalt über file_write und expected_sha256 ausführen. ' +
    'Im IDE-Puffer werden nur Unterschiede Undo-fähig geändert; danach Inhalt und Speicherstatus prüfen. ' +
    'Vorhandene Schlussleerzeilen erhalten; die Anzahl abschließender Zeilenumbrüche nur auf ausdrücklichen Auftrag ändern. ' +
    'Hashkonflikte durch erneutes Lesen und Abgleichen lösen. ' +
    'Vorhandene Benutzeränderungen nicht ungefragt speichern, verwerfen oder mit einer älteren Datenträgerdatei überschreiben. ' +
    'DFM/FMX möglichst mit den nativen Designerwerkzeugen bearbeiten: form_component_create, form_component_delete, ' +
    'form_component_set_property und form_component_move. Für unterstützte Operationen diese Werkzeuge bevorzugen. ' +
    'Ereignisse wie OnClick bevorzugt mit form_component_set_property zuweisen. Der Standardeditor kann für ein freies Ereignis die Methode anlegen. ' +
    'Danach den PAS-Puffer neu lesen und den Rumpf gezielt bearbeiten. Bei Bearbeitung im DFM/FMX-Text zuerst Deklaration und Implementierung ' +
    'in PAS anlegen und erst danach den Methodennamen im Formulartext zuweisen. ' +
    'Formulartext nur für dort nicht unterstützte Änderungen und ausschließlich im IDE-Textpuffer bearbeiten. ' +
    'Projektoptionen mit project_options_read lesen und bevorzugt über project_option_set/project_option_remove ändern. ' +
    'form_show_as_text schaltet normalerweise den vorhandenen PAS-Editor-Tab auf DFM-/FMX-Text um; standardmäßig sind das keine getrennten Tabs. ' +
    'Danach die gewünschte Formulartextdatei über den vollständigen Pfad erneut mit file_read lesen und den tatsächlichen Puffer prüfen. ' +
    'Nicht annehmen, dass der bisher aktive Tab weiterhin PAS-Text enthält. Bei ungespeicherten PAS-Änderungen die Umschaltgrenzen beachten. ' +
    'Direkte Dateibearbeitung ist ein Ausweichweg bei unerreichbarem DAI, geschlossener Datei oder fehlender Operation. ' +
    'Einschränkung nennen und bekannte offene/ungespeicherte Puffer schützen. Einen unbekannten Ladezustand nicht als geschlossen ausgeben; ' +
    'DAI offline bedeutet nicht IDE beendet. ' +
    'Die IDE allein für diese Prüfung nicht ungefragt starten. Berechtigungen werden in der IDE nach Projekt und KI-Chat bzw. MCP-Sitzung abgefragt. ' +
    'project_open liefert einen Auftrag mit request_id. Danach ausschließlich request_id im selben Chat bzw. derselben MCP-Sitzung übergeben, ' +
    'bis finished=true. Ein Client-Timeout bricht den Wechsel nicht ab; nicht erneut starten. Native Speichern/Verwerfen/Abbrechen-Dialoge beachten. ' +
    'Status und ide_windows_list benötigen keine IDE-Projektabfrage; die Phase closing allein beweist noch keinen Speicherdialog.';
end;

function DirectoryFilesSchema(const AProjectDirectory: Boolean): string;
begin
  Result := '{"type":"object","properties":{';
  if AProjectDirectory then
    Result := Result + '"project":{"type":"string"},'
  else
    Result := Result + '"directory":{"type":"string"},';
  Result := Result +
    '"search_pattern":{"type":"string","description":"Bestehender Dateinamenfilter mit * und ?."},' +
    '"filename_regex":{"type":"string","maxLength":256,"description":"Zusätzlicher RegEx-Filter auf den Dateinamen; AND mit search_pattern."},' +
    '"content_query":{"type":"string","maxLength":256,"description":"Filter auf vollständigen Editor-/Designer- oder Dateitext, einschließlich Implementierungen."},' +
    '"content_use_regex":{"type":"boolean","default":false,"description":"content_query als RegEx auswerten; erfordert eine nichtleere content_query."},' +
    '"case_sensitive":{"type":"boolean","default":false,"description":"Groß-/Kleinschreibung bei Inhaltsfiltern und filename_regex beachten."},' +
    '"whole_word":{"type":"boolean","default":false,"description":"Inhaltstreffer nur an vollständigen Unicode-Bezeichnergrenzen."},' +
    '"recursive":{"type":"boolean"},' +
    '"maximum_count":{"type":"integer","minimum":1,"maximum":50000}},"additionalProperties":false';
  if not AProjectDirectory then
    Result := Result + ',"required":["directory"]';
  Result := Result + '}';
end;

class function TDAIMCPCatalog.ListTools: TJSONArray;
begin
  Result := TJSONArray.Create;

  AddTool(Result, 'project_tools_list',
    'Listet Zusatzwerkzeuge geladener IDE-Erweiterungen mit ihren Lese- und Schreibkennzeichen. Bei projektspezifischen Daten zuerst hier nachsehen.',
    '{"type":"object","properties":{"project":{"type":"string"}},"additionalProperties":false}', True);
  AddTool(Result, 'project_tool_call',
    'Ruft ein mit project_tools_list gefundenes Zusatzwerkzeug auf. Schreibende Werkzeuge erfordern zusätzlich Projektschreibrechte. ' +
    'Hinweise der Projekterweiterung beachten.',
    '{"type":"object","properties":{"project":{"type":"string"},"extension":{"type":"string","minLength":1,"maxLength":64},' +
    '"tool":{"type":"string","minLength":1,"maxLength":128},"arguments":{"type":"object"}},' +
    '"required":["extension","tool","arguments"],"additionalProperties":false}', False);
  AddTool(Result, 'ide_ai_status',
    'Liest registrierte OTA-KI-Provider und deren aktivierte Chat-/Instruction-Funktionen; sendet keine Modellanfrage.',
    '{"type":"object","additionalProperties":false}', True);

  AddTool(Result, 'project_index_status',
    'Listet Deklarationsindizes mit Pfad, Datum und Zustand; request_id fragt einen gestarteten Auftrag ab.',
    '{"type":"object","properties":{"request_id":{"type":"string"}},"additionalProperties":false}', True);

  AddTool(Result, 'project_index_build',
    'Erstellt/aktualisiert den Deklarationsindex ausdrücklich als Hintergrundauftrag; kein automatischer Aufbau bei Suchen.',
    '{"type":"object","properties":{"scope":{"type":"string","enum":["project","group","delphi","getit"],"default":"group"}},' +
    '"additionalProperties":false}', False);

  AddTool(Result, 'project_index_delete',
    'Löscht ausschließlich den gewählten DAI-Index samt SQLite-Nebendateien. Laufende Indexaufträge verhindern Löschen.',
    '{"type":"object","properties":{"scope":{"type":"string","enum":["project","group","delphi","getit"],"default":"group"}},' +
    '"additionalProperties":false}', False);

  AddTool(Result, 'symbols_search',
    'Durchsucht vorhandene Deklarationsindizes. Meldet fehlenden Index und mögliche veraltete Quellen; liest keine aktuellen Quelldateien.',
    '{"type":"object","properties":{"scope":{"type":"string","enum":["project","group","delphi","getit"],"default":"group"},' +
    '"query":{"type":"string","minLength":1,"maxLength":512},"visibility":{"type":"string","enum":["all","public","published",' +
    '"protected","private"],"default":"all"},"maximum_results":{"type":"integer","minimum":1,"maximum":1000,"default":100}},' +
    '"required":["query"],"additionalProperties":false}', True);

  AddTool(Result, 'symbols_query',
    'Führt eine begrenzte schreibgeschützte SELECT/WITH-Abfrage auf dem gewählten Index aus; Parameter als JSON-Objekt.',
    '{"type":"object","properties":{"scope":{"type":"string","enum":["project","group","delphi","getit"],"default":"group"},' +
    '"sql":{"type":"string","minLength":1,"maxLength":65536},"parameters":{"type":"object"},"maximum_rows":{"type":"integer",' +
    '"minimum":1,"maximum":1000,"default":100}},"required":["sql"],"additionalProperties":false}', True);

  AddTool(Result, 'ide_status',
    'Liefert Server-, IDE-, Projekt-, Chat- und Berechtigungsstatus sowie kompakte Indexhinweise.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'ide_window_control', 'Minimiert/restauriert die IDE, fordert Vorder-/Hintergrund an oder schließt normal mit Speicherrückfragen.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {"type":"object","required":["action"],"properties":{
      "action":{"type":"string","enum":["minimize","restore","foreground","background","close"]}},"additionalProperties":false}
    ''', False);
    {$ELSE}
    '{"type":"object","required":["action"],"properties":{' + sLineBreak +
    '  "action":{"type":"string","enum":["minimize","restore","foreground","background","close"]}},"additionalProperties":false}'
    , False);
    {$IFEND}
  AddTool(Result, 'ide_logs_read', 'Liest die letzten X Compiler-/Debuggerlogzeilen oder einen einzelnen Eintrag; verändert keine Logansicht.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {"type":"object","properties":{
      "source":{"type":"string","enum":["build","events"],"default":"build"},
      "last_count":{"type":"integer","minimum":1,"maximum":1000,"default":50},
      "index":{"type":"integer","minimum":0},
      "maximum_characters":{"type":"integer","minimum":1,"maximum":200000,"default":20000}},"additionalProperties":false}
    ''', True);
    {$ELSE}
    '{"type":"object","properties":{' + sLineBreak +
    '  "source":{"type":"string","enum":["build","events"],"default":"build"},' + sLineBreak +
    '  "last_count":{"type":"integer","minimum":1,"maximum":1000,"default":50},' + sLineBreak +
    '  "index":{"type":"integer","minimum":0},' + sLineBreak +
    '  "maximum_characters":{"type":"integer","minimum":1,"maximum":200000,"default":20000}},"additionalProperties":false}'
    , True);
    {$IFEND}
  AddTool(Result, 'debugger_stacktrace', 'Liest den Stack eines angehaltenen Debuggerthreads über ToolsAPI; setzt die Ausführung nicht fort.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {"type":"object","properties":{
      "process_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Prozess-ID; 0 wählt den aktuellen Debuggerprozess."},
      "thread_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Thread-ID; 0 wählt den aktuellen Thread."},
      "maximum_frames":{"type":"integer","minimum":1,"maximum":500,"default":50},
      "maximum_characters":{"type":"integer","minimum":1,"maximum":200000,"default":20000}},"additionalProperties":false}
    ''', True);
    {$ELSE}
    '{"type":"object","properties":{' + sLineBreak +
    '  "process_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Prozess-ID; 0 wählt den aktuellen Debuggerprozess."},' + sLineBreak +
    '  "thread_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Thread-ID; 0 wählt den aktuellen Thread."},' + sLineBreak +
    '  "maximum_frames":{"type":"integer","minimum":1,"maximum":500,"default":50},' + sLineBreak +
    '  "maximum_characters":{"type":"integer","minimum":1,"maximum":200000,"default":20000}},"additionalProperties":false}'
    , True);
    {$IFEND}
  AddTool(Result, 'debugger_threads_list', 'Listet Threads des aktuellen, ausgewählten oder aller Debuggerprozesse, einschließlich gedebuggter Subprozesse.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {"type":"object","properties":{
      "process_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Prozess-ID; 0 wählt den aktuellen Debuggerprozess."},
      "all_processes":{"type":"boolean","default":false},
      "maximum_threads":{"type":"integer","minimum":1,"maximum":5000,"default":200}},"additionalProperties":false}
    ''', True);
    {$ELSE}
    '{"type":"object","properties":{' + sLineBreak +
    '  "process_id":{"type":"integer","minimum":0,"maximum":4294967295,"default":0,"description":"OS-Prozess-ID; 0 wählt den aktuellen Debuggerprozess."},' + sLineBreak +
    '  "all_processes":{"type":"boolean","default":false},' + sLineBreak +
    '  "maximum_threads":{"type":"integer","minimum":1,"maximum":5000,"default":200}},"additionalProperties":false}'
    , True);
    {$IFEND}
  AddTool(Result, 'project_activate',
    'Aktiviert ein bereits geöffnetes Projekt der Projektgruppe vor dem Zugriff auf dessen Optionen.',
    '{"type":"object","properties":{' +
    '"project":{"type":"string"}' +
    '},"additionalProperties":false,"required":["project"]}',
    False);
  AddTool(Result, 'project_options_configurations',
    'Listet Konfigurationen, Eltern, Plattformen und aktive Auswahl des aktiven Projekts.',
    '{"type":"object","properties":{' +
    '"project":{"type":"string"}' +
    '},"additionalProperties":false}',
    True);
  AddTool(Result, 'project_resources_list',
    'Listet deklarierte Ressourcen aus Projekt > Ressourcen und Bilder mit Quelldatei, Typ, Bezeichner und Herkunft.',
    '{"type":"object","properties":{"project":{"type":"string"}},"additionalProperties":false}', True);
  AddTool(Result, 'project_resource_add',
    'Fügt dem geladenen Delphi-Projekt eine Ressource mit Quelldatei, Typ und Bezeichner hinzu. Speichern separat mit project_save.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"},"resource_type":{"type":"string"},' +
    '"resource_id":{"type":"string"}},"required":["file","resource_type","resource_id"],"additionalProperties":false}', False);
  AddTool(Result, 'project_resource_update',
    'Ändert eine vorhandene Projektressource, ausgewählt über resource_type und resource_id. Speichern separat mit project_save.',
    '{"type":"object","properties":{"project":{"type":"string"},"resource_type":{"type":"string"},"resource_id":{"type":"string"},' +
    '"new_file":{"type":"string"},"new_resource_type":{"type":"string"},"new_resource_id":{"type":"string"}},' +
    '"required":["resource_type","resource_id"],"additionalProperties":false}', False);
  AddTool(Result, 'project_resource_remove',
    'Entfernt den Ressourceneintrag aus dem geladenen Delphi-Projekt. Speichern separat mit project_save.',
    '{"type":"object","properties":{"project":{"type":"string"},"resource_type":{"type":"string"},"resource_id":{"type":"string"}},' +
    '"required":["resource_type","resource_id"],"additionalProperties":false}', False);
  AddTool(Result, 'project_options_read',
    'Liest effektive/lokale Werte und Herkunft; ohne names explizite Eltern-/Plattformoptionen, mehrdeutige Quellen werden benannt.',
    '{"type":"object","properties":{' +
    '"project":{"type":"string"},' +
    '"configuration":{"type":"string","description":"SDK-Schlüssel oder eindeutiger Konfigurationsname; Base für gemeinsame Optionen.","default":"active"},' +
    '"platform":{"type":"string","description":"Leer für alle Plattformen; sonst z.B. Win32 oder Win64.","default":"active"},' +
    '"names":{"type":"array","items":{"type":"string"},"maxItems":1000},' +
    '"maximum_options":{"type":"integer","minimum":1,"maximum":1000,"default":200}' +
    '},"additionalProperties":false}',
    True);
  AddTool(Result, 'project_option_set',
    'Setzt einen eigenen Wert am ausdrücklichen Konfigurations-/Plattformziel; bleibt ungespeichert bis project_save. ' +
    'Zusatzparameter und Build-Ereignisse erfordern eine Einmalfreigabe.',
    '{"type":"object","properties":{' +
    '"project":{"type":"string"},' +
    '"configuration":{"type":"string","description":"SDK-Schlüssel oder eindeutiger Konfigurationsname; Base für gemeinsame Optionen."},' +
    '"platform":{"type":"string","description":"Leer für alle Plattformen; sonst z.B. Win32 oder Win64."},' +
    '"name":{"type":"string"},' +
    '"value":{"type":"string","maxLength":65536,' +
    '"description":"Leer nur für bekannte Delphi-Listen mit merge_mode=replace; sonst vor Änderungen abgewiesen."},' +
    '"merge_mode":{"type":"string","enum":["preserve","merge","replace"],"default":"preserve"}' +
    '},"additionalProperties":false,"required":["configuration","platform","name","value"]}',
    False);
  AddTool(Result, 'project_option_remove',
    'Entfernt die eigene Option mit ToolsAPI.Remove; danach gilt wieder Vererbung. Speichern separat. ' +
    'Das Entfernen von Zusatzparametern oder Build-Ereignissen erfordert eine Einmalfreigabe.',
    '{"type":"object","properties":{' +
    '"project":{"type":"string"},' +
    '"configuration":{"type":"string","description":"SDK-Schlüssel oder eindeutiger Konfigurationsname; Base für gemeinsame Optionen."},' +
    '"platform":{"type":"string","description":"Leer für alle Plattformen; sonst z.B. Win32 oder Win64."},' +
    '"name":{"type":"string"}' +
    '},"additionalProperties":false,"required":["configuration","platform","name"]}',
    False);
  AddTool(Result, 'editor_context',
    'Liest Projektgruppe, aktives Projekt, aktiven Editor und Cursor. Auswahl und Liste geladener Dateien sind optional. ' +
    'Modus lines: Zeilen um Cursor/Auswahl. enclosing: umgebende Methode oder Typdeklaration. ' +
    'adjacent_blocks: vollständige benachbarte Blöcke vor/nach Cursor oder Auswahl. Text stammt aus dem IDE-Puffer.',
    '{"type":"object","properties":{' +
    '"mode":{"type":"string","enum":["position","lines","enclosing","adjacent_blocks"],"default":"position"},' +
    '"include_open_files":{"type":"boolean","default":false},' +
    '"include_selection":{"type":"boolean","default":false},' +
    '"lines_before":{"type":"integer","minimum":0,"maximum":200,"default":5},' +
    '"lines_after":{"type":"integer","minimum":0,"maximum":200,"default":5},' +
    '"blocks_before":{"type":"integer","minimum":0,"maximum":10,"default":1},' +
    '"blocks_after":{"type":"integer","minimum":0,"maximum":10,"default":1},' +
    '"maximum_characters":{"type":"integer","minimum":1,"maximum":65536,"default":16000,' +
    '"description":"Gemeinsame Begrenzung für Quelltext und Auswahl; vollständige Blöcke werden nicht abgeschnitten."}},' +
    '"additionalProperties":false}', True);
  AddTool(Result, 'open_files_list',
    'Listet geladene IDE-Dateien auch ohne Editor-Tab, einschließlich Projektgruppe, Projektdateien und zugehöriger Formular-/Quelltextdateien.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'projects_list',
    'Liefert kompakte Projektinfos mit Typ, Framework, aktivem Buildziel, DPROJ-Format, Package-Status und Indexhinweisen.',
    '{"type":"object","additionalProperties":false}', True);

  AddTool(
    Result,
    'project_files_list',
    'Listet Units und weitere Dateien eines geöffneten Projekts.',
    '{"type":"object","properties":{"project":{"type":"string"}},"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'project_directory_files_list',
    'Listet Projektverzeichnis-Dateien, optional mit RegEx für Dateinamen und einem vollständigen Inhaltsfilter.',
    DirectoryFilesSchema(True),
    True
  );
  AddTool(
    Result,
    'directory_files_list',
    'Listet freigegebene Verzeichnis-Dateien, optional mit RegEx für Dateinamen und einem vollständigen Inhaltsfilter.',
    DirectoryFilesSchema(False),
    True
  );
  AddTool(Result, 'reference_roots_list', 'Listet schreibgeschützte Delphi-, Demo-, GetIt- und zusätzliche Referenzpfade.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'source_search', 'Sucht Text oder mit use_regex=true RegEx; filename_regex filtert Dateinamen. interfaces_only=false durchsucht Implementierungen.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "query": {
          "type": "string",
          "minLength": 1,
          "maxLength": 256
        },
        "use_regex": {
          "type": "boolean",
          "default": false,
          "description": "query als RegEx statt als wörtlichen Text auswerten."
        },
        "filename_regex": {
          "type": "string",
          "maxLength": 256,
          "description": "Zusätzlicher RegEx-Filter auf den Dateinamen; AND mit file_patterns."
        },
        "scope": {
          "type": "string",
          "enum": [
            "project",
            "group",
            "references",
            "all"
          ],
          "default": "all"
        },
        "project": {
          "type": "string"
        },
        "directory": {
          "type": "string"
        },
        "file_patterns": {
          "type": "array",
          "items": {
            "type": "string",
            "minLength": 1,
            "maxLength": 256
          },
          "maxItems": 100
        },
        "interfaces_only": {
          "type": "boolean",
          "default": true
        },
        "case_sensitive": {
          "type": "boolean"
        },
        "whole_word": {
          "type": "boolean"
        },
        "maximum_results": {
          "type": "integer",
          "minimum": 1,
          "maximum": 1000
        },
        "maximum_files": {
          "type": "integer",
          "minimum": 1,
          "maximum": 100000
        },
        "timeout_ms": {
          "type": "integer",
          "minimum": 1,
          "maximum": 30000
        }
      },
      "required": [
        "query"
      ],
      "additionalProperties": false
    }
    ''', True);
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "query": {' + sLineBreak +
    '      "type": "string",' + sLineBreak +
    '      "minLength": 1,' + sLineBreak +
    '      "maxLength": 256' + sLineBreak +
    '    },' + sLineBreak +
    '    "use_regex": {' + sLineBreak +
    '      "type": "boolean",' + sLineBreak +
    '      "default": false,' + sLineBreak +
    '      "description": "query als RegEx statt als wörtlichen Text auswerten."' + sLineBreak +
    '    },' + sLineBreak +
    '    "filename_regex": {' + sLineBreak +
    '      "type": "string",' + sLineBreak +
    '      "maxLength": 256,' + sLineBreak +
    '      "description": "Zusätzlicher RegEx-Filter auf den Dateinamen; AND mit file_patterns."' + sLineBreak +
    '    },' + sLineBreak +
    '    "scope": {' + sLineBreak +
    '      "type": "string",' + sLineBreak +
    '      "enum": [' + sLineBreak +
    '        "project",' + sLineBreak +
    '        "group",' + sLineBreak +
    '        "references",' + sLineBreak +
    '        "all"' + sLineBreak +
    '      ],' + sLineBreak +
    '      "default": "all"' + sLineBreak +
    '    },' + sLineBreak +
    '    "project": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "directory": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "file_patterns": {' + sLineBreak +
    '      "type": "array",' + sLineBreak +
    '      "items": {' + sLineBreak +
    '        "type": "string",' + sLineBreak +
    '        "minLength": 1,' + sLineBreak +
    '        "maxLength": 256' + sLineBreak +
    '      },' + sLineBreak +
    '      "maxItems": 100' + sLineBreak +
    '    },' + sLineBreak +
    '    "interfaces_only": {' + sLineBreak +
    '      "type": "boolean",' + sLineBreak +
    '      "default": true' + sLineBreak +
    '    },' + sLineBreak +
    '    "case_sensitive": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    },' + sLineBreak +
    '    "whole_word": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_results": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 1000' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_files": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 100000' + sLineBreak +
    '    },' + sLineBreak +
    '    "timeout_ms": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 30000' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "required": [' + sLineBreak +
    '    "query"' + sLineBreak +
    '  ],' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    , True);
    {$IFEND}
  AddTool(Result, 'ide_windows_list', 'Liest VCL- und native Fenster der IDE; liest DAI-Berechtigungsdialoge und Eingabefeldtexte nicht aus.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "include_children": {
          "type": "boolean"
        },
        "maximum_windows": {
          "type": "integer",
          "minimum": 1,
          "maximum": 100
        },
        "maximum_controls": {
          "type": "integer",
          "minimum": 1,
          "maximum": 500
        },
        "timeout_ms": {
          "type": "integer",
          "minimum": 1,
          "maximum": 2000
        }
      },
      "additionalProperties": false
    }
    ''', True);
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "include_children": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_windows": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 100' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_controls": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 500' + sLineBreak +
    '    },' + sLineBreak +
    '    "timeout_ms": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 2000' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    , True);
    {$IFEND}
  AddTool(Result, 'debugger_windows_list', 'Liest native Fenster des aktuellen Debuggerprozesses ohne ihn fortzusetzen; angehaltene Fenstertexte können fehlen.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "include_children": {
          "type": "boolean"
        },
        "maximum_windows": {
          "type": "integer",
          "minimum": 1,
          "maximum": 100
        },
        "maximum_controls": {
          "type": "integer",
          "minimum": 1,
          "maximum": 500
        },
        "timeout_ms": {
          "type": "integer",
          "minimum": 1,
          "maximum": 2000
        }
      },
      "additionalProperties": false
    }
    ''', True);
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "include_children": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_windows": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 100' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_controls": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 500' + sLineBreak +
    '    },' + sLineBreak +
    '    "timeout_ms": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 2000' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    , True);
    {$IFEND}
  AddTool(
    Result,
    'reference_files_list',
    'Listet Referenzdateien, optional mit RegEx für Dateinamen und einem vollständigen Inhaltsfilter.',
    DirectoryFilesSchema(False),
    True
  );
  AddTool(
    Result,
    'file_read',
    'Liest den aktuellen Inhalt, bei Pascal-Units standardmäßig bis implementation. ' +
    'Für Änderungen interfaces_only=false verwenden. Externe Einzeldateien können eine Einmalbestätigung in der IDE erfordern.',
    '{"type":"object","properties":{"file":{"type":"string"},"maximum_characters":{"type":"integer","minimum":0},' +
    '"interfaces_only":{"type":"boolean","default":true}},"required":["file"],"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'reference_file_read',
    'Liest ReadOnly-Referenzquellen, bei Pascal-Units standardmäßig bis implementation; interfaces_only=false liefert auch Implementierungen.',
    '{"type":"object","properties":{"file":{"type":"string"},"maximum_characters":{"type":"integer","minimum":0},' +
    '"interfaces_only":{"type":"boolean","default":true}},"required":["file"],"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'code_insight_status',
    'Listet die IDE-Code-Insight-Provider und deren semantische Fähigkeiten für eine optionale Datei.',
    '{"type":"object","properties":{"file":{"type":"string"}},"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'code_definition',
    'Ermittelt die Definition eines Symbols über den bereits von Delphi verwendeten Code-Insight-/LSP-Provider.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "file": {
          "type": "string"
        },
        "line": {
          "type": "integer",
          "minimum": 1
        },
        "character": {
          "type": "integer",
          "minimum": 0
        },
        "timeout_ms": {
          "type": "integer",
          "minimum": 100,
          "maximum": 60000
        }
      },
      "required": [
        "file",
        "line",
        "character"
      ],
      "additionalProperties": false
    }
    ''',
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "file": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "line": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1' + sLineBreak +
    '    },' + sLineBreak +
    '    "character": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 0' + sLineBreak +
    '    },' + sLineBreak +
    '    "timeout_ms": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 100,' + sLineBreak +
    '      "maximum": 60000' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "required": [' + sLineBreak +
    '    "file",' + sLineBreak +
    '    "line",' + sLineBreak +
    '    "character"' + sLineBreak +
    '  ],' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    ,
    {$IFEND}
    True
  );
  AddTool(
    Result,
    'code_hover',
    'Liest Help Insight an einer Editorposition; die Datei muss in einem Code-Editor geöffnet sein.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "file": {
          "type": "string"
        },
        "line": {
          "type": "integer",
          "minimum": 1
        },
        "column": {
          "type": "integer",
          "minimum": 1
        },
        "timeout_ms": {
          "type": "integer",
          "minimum": 100,
          "maximum": 60000
        }
      },
      "required": [
        "file",
        "line",
        "column"
      ],
      "additionalProperties": false
    }
    ''',
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "file": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "line": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1' + sLineBreak +
    '    },' + sLineBreak +
    '    "column": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1' + sLineBreak +
    '    },' + sLineBreak +
    '    "timeout_ms": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 100,' + sLineBreak +
    '      "maximum": 60000' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "required": [' + sLineBreak +
    '    "file",' + sLineBreak +
    '    "line",' + sLineBreak +
    '    "column"' + sLineBreak +
    '  ],' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    ,
    {$IFEND}
    True
  );
  AddTool(
    Result,
    'file_diagnostics',
    'Liest Error-Insight-Diagnosen einer geladenen Datei. Die IDE meldet keine Diagnoseversion; eine leere Liste beweist keine aktuelle Codeprüfung.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'project_context',
    'Liest den aktiven Delphi-Projekt-, Plattform-, Build-Konfigurations- und Compilerkontext.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "project": {
          "type": "string"
        },
        "include_files": {
          "type": "boolean"
        },
        "maximum_files": {
          "type": "integer",
          "minimum": 1,
          "maximum": 50000
        },
        "include_compiler_options": {
          "type": "boolean"
        }
      },
      "additionalProperties": false
    }
    ''',
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "project": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "include_files": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    },' + sLineBreak +
    '    "maximum_files": {' + sLineBreak +
    '      "type": "integer",' + sLineBreak +
    '      "minimum": 1,' + sLineBreak +
    '      "maximum": 50000' + sLineBreak +
    '    },' + sLineBreak +
    '    "include_compiler_options": {' + sLineBreak +
    '      "type": "boolean"' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    ,
    {$IFEND}
    True
  );
  AddTool(
    Result,
    'file_write',
    'Ersetzt Editorpuffer. Geschlossene Dateien benötigen save=true, externe Pfade ggf. eine Einmalbestätigung. Neue Projektdateien verwenden globale Freigaben. ' +
    'DAI-Berechtigungen und KI-Clientkonfigurationen sind gesperrt. ' +
    'Für DFM/FMX möglichst die nativen Designerwerkzeuge verwenden. ' +
    'Formulartext ausschließlich im IDE-Textpuffer ändern. Pascal-Einrückung folgt den Optionen der Zieldatei; ' +
    'indentation_normalized meldet Tab-Umwandlungen. Tabs in Kommentaren und Stringliteralen bleiben erhalten.',
    '{"type":"object","properties":{"file":{"type":"string"},"content":{"type":"string"},"expected_sha256":{"type":"string"},' +
    '"save":{"type":"boolean"}},"required":["file","content"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'file_edit',
    'Ersetzt eindeutige Textstellen im aktuellen vollständigen Inhalt. Für externe Dateien kann die IDE einmalig nachfragen. ' +
    'DAI-Berechtigungen und KI-Clientkonfigurationen sind gesperrt. ' +
    'Alle edits beziehen sich auf denselben ursprünglichen Inhalt. ' +
    'old_text muss genau einmal vorkommen. Für Einfügungen Kontext mit angeben, für Löschen new_text leer lassen. ' +
    'Offene Editorpuffer werden gezielt und Undo-fähig geändert; save ist standardmäßig false. ' +
    'Pascal-Einrückung folgt den Optionen der Zieldatei; indentation_normalized meldet Tab-Umwandlungen. ' +
    'Für DFM/FMX möglichst die nativen Designerwerkzeuge verwenden.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"expected_sha256":{"type":"string","minLength":1},' +
    '"edits":{"type":"array","minItems":1,"maxItems":1000,"items":{"type":"object","properties":{' +
    '"old_text":{"type":"string","minLength":1},"new_text":{"type":"string"}},"required":["old_text","new_text"],"additionalProperties":false}},' +
    '"save":{"type":"boolean","default":false}},"required":["file","expected_sha256","edits"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_create',
    'Erstellt Console- oder VCL-Projekt in der aktuellen Projektgruppe, bei VCL mit Hauptformular. ' +
    'Außerhalb globaler Verzeichnisfreigaben ist eine Einmalbestätigung in der IDE nötig. ' +
    'save=false erzeugt ungespeicherte OTA-Module. close_others=true schließt vorher die Projektgruppe; Delphi-Speichern/Abbrechen bleibt wirksam.',
    {$IF CompilerVersion >= 36.0}  // Delphi 12+
    '''
    {
      "type": "object",
      "properties": {
        "name": {
          "type": "string"
        },
        "directory": {
          "type": "string"
        },
        "project_kind": {
          "type": "string",
          "enum": [
            "console",
            "vcl"
          ]
        },
        "save": {
          "type": "boolean",
          "default": true
        },
        "close_others": {
          "type": "boolean",
          "default": false
        }
      },
      "required": [
        "name",
        "directory"
      ],
      "additionalProperties": false
    }
    ''',
    {$ELSE}
    '{' + sLineBreak +
    '  "type": "object",' + sLineBreak +
    '  "properties": {' + sLineBreak +
    '    "name": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "directory": {' + sLineBreak +
    '      "type": "string"' + sLineBreak +
    '    },' + sLineBreak +
    '    "project_kind": {' + sLineBreak +
    '      "type": "string",' + sLineBreak +
    '      "enum": [' + sLineBreak +
    '        "console",' + sLineBreak +
    '        "vcl"' + sLineBreak +
    '      ]' + sLineBreak +
    '    },' + sLineBreak +
    '    "save": {' + sLineBreak +
    '      "type": "boolean",' + sLineBreak +
    '      "default": true' + sLineBreak +
    '    },' + sLineBreak +
    '    "close_others": {' + sLineBreak +
    '      "type": "boolean",' + sLineBreak +
    '      "default": false' + sLineBreak +
    '    }' + sLineBreak +
    '  },' + sLineBreak +
    '  "required": [' + sLineBreak +
    '    "name",' + sLineBreak +
    '    "directory"' + sLineBreak +
    '  ],' + sLineBreak +
    '  "additionalProperties": false' + sLineBreak +
    '}'
    ,
    {$IFEND}
    False
  );
  AddTool(
    Result,
    'project_open',
    'Öffnet ein Projekt als Auftrag mit request_id. ' +
    'Projekt- und Gruppenpfade außerhalb globaler Freigaben erfordern eine Einmalbestätigung in der IDE. ' +
    'close_others=true schließt vorher die Gruppe; GROUPPROJ ersetzt sie. ' +
    'Delphi-Speichern/Abbrechen bleibt wirksam. Nur request_id fragt den Status ab; Timeout bricht den Wechsel nicht ab.',
    '{"type":"object","properties":{"file":{"type":"string"},"close_others":{"type":"boolean","default":false},' +
    '"request_id":{"type":"string","maxLength":128}},"anyOf":[{"required":["file"]},{"required":["request_id"]}],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_save',
    'Speichert ein geöffnetes Projekt.',
    '{"type":"object","properties":{"project":{"type":"string"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_remove',
    'Entfernt ein Projekt nach zusätzlicher Rückfrage aus der aktuellen Projektgruppe.',
    '{"type":"object","properties":{"project":{"type":"string"}},"required":["project"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'unit_create',
    'Erstellt eine Unit für ein geöffnetes Projekt. Außerhalb freigegebener Verzeichnisse fragt die IDE einmalig nach.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"},"source":{"type":"string"}},"required":["file"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'form_unit_create',
    'Erstellt eine VCL-Form-Unit für ein geöffnetes Projekt. Außerhalb freigegebener Verzeichnisse fragt die IDE einmalig für PAS und DFM nach.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"},"form_name":{"type":"string"},' +
    '"ancestor_name":{"type":"string"}},"required":["file"],"additionalProperties":false}',
    False
  );
  AddTool(Result, 'file_open',
    'Öffnet Projekt- und Referenzdateien oder zeigt bereits geladene Dateien. ' +
    'DAI-Berechtigungen und KI-Clientkonfigurationen sind gesperrt. ' +
    'Mit line zur Quellstelle springen. Geladene DPR/DPK werden als Projektquelltext angezeigt.',
    '{"type":"object","properties":{"file":{"type":"string"},' +
    '"line":{"type":"integer","minimum":1,"maximum":2147483647,"description":"Zeile im aktuellen Quelltext (ab 1)."},' +
    '"column":{"type":"integer","minimum":1,"maximum":32767,"description":"Visuelle Editorspalte (ab 1, Standard 1); erfordert line."}},' +
    '"required":["file"],"additionalProperties":false}',
    False);
  AddTool(Result, 'file_activate', 'Aktiviert eine Datei mit denselben Zugriffsgrenzen wie file_open. Mit line zur Quellstelle springen.',
    '{"type":"object","properties":{"file":{"type":"string"},' +
    '"line":{"type":"integer","minimum":1,"maximum":2147483647,"description":"Zeile im aktuellen Quelltext (ab 1)."},' +
    '"column":{"type":"integer","minimum":1,"maximum":32767,"description":"Visuelle Editorspalte (ab 1, Standard 1); erfordert line."}},' +
    '"required":["file"],"additionalProperties":false}',
    False);
  AddTool(Result, 'editor_tab_close', 'Schließt nur den geöffneten Quelltext-Tab zur Datei und erhält Delphis Speicherrückfrage.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}', False);
  AddTool(Result, 'file_close',
    'Entlädt eine Datei, ein Projekt oder eine Projektgruppe über die IDE. Gespeicherte Gruppenmitglieder schließen die Gruppe als Ganzes. ' +
    'Delphis Speicherrückfragen bleiben erhalten. Für einen einzelnen Editor-Tab editor_tab_close verwenden.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}', False);
  AddTool(
    Result,
    'project_file_remove',
    'Entfernt eine Datei aus einem geöffneten Projekt, ohne sie vom Datenträger zu löschen.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"}},"required":["file"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'form_show_as_text',
    'Zeigt DFM/FMX als Text im vorhandenen Editor-Tab. Änderungen möglichst mit den nativen Designerwerkzeugen ausführen; ' +
    'Formulartext nur verwenden, wenn die benötigte Operation dort nicht unterstützt wird.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'options_search',
    'Sucht Optionsnamen, deutsche/englische Begriffe und verfügbare IDE-Insight-Metadaten; liest keine Optionswerte und öffnet keine Dialoge.',
    '{"type":"object","properties":{"query":{"type":"string"},"scope":{"type":"string","enum":["all","ide","project","insight"]},' +
    '"project":{"type":"string"},"maximum_results":{"type":"integer","minimum":1,"maximum":500}},"required":["query"],"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'options_open',
    'Öffnet IDE-/Projektoptionen und wählt eine Option, bevorzugt über IDE Insight. Liefert request_id; Status nur mit request_id abfragen. ' +
    'configuration/platform ändern ausdrücklich die aktive Projektauswahl. scope=insight zeigt nur den Suchfilter.',
    '{"type":"object","properties":{"scope":{"type":"string","enum":["project","ide","insight"]},"project":{"type":"string"},' +
    '"area":{"type":"string"},"page":{"type":"string"},"option":{"type":"string"},"control":{"type":"string"},' +
    '"query":{"type":"string"},"configuration":{"type":"string"},"platform":{"type":"string"},"request_id":{"type":"string"}},' +
    '"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'package_install',
    'Installiert eine erzeugte Design-Time-BPL in dieser IDE; project oder vollständiger file-Pfad, sonst aktives Package. Vorher separat kompilieren.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'package_uninstall',
    'Deinstalliert ein Package aus dieser IDE, ohne die BPL zu löschen; project oder vollständiger file-Pfad, sonst aktives Package.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'package_is_installed',
    'Prüft die Registrierung eines Packages in dieser IDE; liefert installed, registered, enabled und loaded getrennt. project oder file, sonst aktives Package.',
    '{"type":"object","properties":{"project":{"type":"string"},"file":{"type":"string"}},"additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'project_compile',
    'Kompiliert ein geöffnetes Projekt mit Make oder Build. ' +
    'Prüft vor dem Build die wirksamen Zusatzparameter und Build-Ereignisse.',
    '{"type":"object","properties":{"project":{"type":"string"},"full_build":{"type":"boolean"},"clear_messages":{"type":"boolean"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_group_compile',
    'Kompiliert alle Projekte der aktuellen Projektgruppe. ' +
    'Prüft vorab die Zusatzparameter und Build-Ereignisse aller Projekte.',
    '{"type":"object","properties":{"full_build":{"type":"boolean"},"clear_messages":{"type":"boolean"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_run',
    'Startet ein Projekt mit oder ohne Debugger; optional wird vorher kompiliert. ' +
    'Prüft auch vor einem möglichen automatischen Debugger-Build die Zusatzparameter und Build-Ereignisse.',
    '{"type":"object","properties":{"project":{"type":"string"},"debugger":{"type":"boolean"},"build_first":{"type":"boolean"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'project_stop',
    'Stoppt das mit oder ohne Debugger laufende Projekt.',
    '{"type":"object","properties":{"project":{"type":"string"},"debugger":{"type":"boolean"}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'ide_dialog_inspect',
    'Liest den aktiven sichtbaren modalen VCL-Dialog mit Buttons und einem kurzlebigen Snapshot-Token. Eingabefeldtexte und DAI-Freigaben sind ausgeschlossen.',
    '{"type":"object","additionalProperties":false}',
    True
  );
  AddTool(
    Result,
    'ide_dialog_click',
    'Klickt einen sichtbaren aktivierten Button des unveränderten zuvor erkannten VCL-Dialogs. DAI-Freigaben und WinAPI-Dialoge sind ausgeschlossen.',
    '{"type":"object","properties":{"snapshot_token":{"type":"string"},"button_name":{"type":"string"}},' +
    '"required":["snapshot_token","button_name"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'ide_dialog_close',
    'Schließt den unveränderten zuvor erkannten VCL-Dialog durch Form.ModalResult. DAI-Freigaben und WinAPI-Dialoge sind ausgeschlossen.',
    '{"type":"object","properties":{"snapshot_token":{"type":"string"},"modal_result":{"type":"integer","minimum":1,"maximum":65535}},' +
    '"required":["snapshot_token","modal_result"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'ui_message_box',
    'Zeigt eine MessageBox in der Delphi-IDE.',
    '{"type":"object","properties":{"title":{"type":"string"},"message":{"type":"string"},"kind":{"type":"string","enum":["information","warning","error","confirmation"]}},' +
    '"required":["message"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'ui_input_box',
    'Zeigt eine InputBox in der Delphi-IDE.',
    '{"type":"object","properties":{"title":{"type":"string"},"prompt":{"type":"string"},"default_value":{"type":"string"}},"required":["prompt"],"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'ui_balloon_hint',
    'Zeigt einen BalloonHint am Hauptfenster der Delphi-IDE.',
    '{"type":"object","properties":{"title":{"type":"string"},"message":{"type":"string"},"timeout_ms":{"type":"integer","minimum":1000,"maximum":60000}},' +
    '"required":["message"],"additionalProperties":false}',
    False
  );
  AddTool(Result, 'form_designer_inspect', 'Liest Komponenten, Auswahl und skalare veröffentlichte Eigenschaften eines geladenen Formdesigners.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}', True);
  AddTool(Result, 'form_show_designer', 'Öffnet ein Workspace-Formular bei Bedarf und zeigt seinen Formdesigner.',
    '{"type":"object","properties":{"file":{"type":"string"}},"required":["file"],"additionalProperties":false}', False);
  AddTool(Result, 'form_components_search', 'Sucht geladene Designerkomponenten nach Name, Klasse und Parent; optional RegEx für den Namen.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"query":{"type":"string","default":""},' +
    '"class_name":{"type":"string","default":""},"parent":{"type":"string"},"use_regex":{"type":"boolean","default":false},' +
    '"case_sensitive":{"type":"boolean","default":false},"maximum_results":{"type":"integer","minimum":1,"maximum":4096,"default":100}},' +
    '"required":["file"],"additionalProperties":false}', True);
  AddTool(Result, 'form_components_select', 'Selektiert benannte Komponenten über ToolsAPI; optional Auswahl erweitern und fokussieren.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},' +
    '"components":{"type":"array","items":{"type":"string","minLength":1},"minItems":1,"maxItems":1000},' +
    '"add_to_selection":{"type":"boolean","default":false},"focus":{"type":"boolean","default":true}},' +
    '"required":["file","components"],"additionalProperties":false}', False);
  AddTool(Result, 'form_component_properties',
    'Liest Eigenschaften einer Designerkomponente; optional Propertypfade wie Font.Size. Bei Ereignissen zeigt display_value den Methodennamen.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"component":{"type":"string","minLength":1},' +
    '"properties":{"type":"array","items":{"type":"string","minLength":1},"maxItems":1000}},' +
    '"required":["file","component"],"additionalProperties":false}', True);
  AddTool(Result, 'form_component_set_property',
    'Setzt eine Property im geladenen Designer über den nativen Propertyeditor, etwa Name oder OnClick. Bei Ereignissen ist value der Methodenname als String. ' +
    'Der Standardeditor kann bei einem freien Ereignis die Methode in PAS anlegen. Bei belegtem Ereignis kann ein neuer Name den bisherigen Handler umbenennen. ' +
    'Belegung zuerst lesen, PAS nach Änderung erneut lesen. Speichert nicht.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"component":{"type":"string","minLength":1},' +
    '"property":{"type":"string","minLength":1},"value":{"type":["string","number","boolean","null"]}},' +
    '"required":["file","component","property","value"],"additionalProperties":false}', False);
  AddTool(Result, 'form_component_move',
    'Ändert Position (x/y = Left/Top), Größe (width/height) und optional Parent im geladenen Designer. Fehlende Werte bleiben erhalten. ' +
    'Ohne Parent-Angabe bleibt der bisherige Parent bestehen. Für DFM/FMX bevorzugen; speichert nicht.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"component":{"type":"string","minLength":1},' +
    '"x":{"type":"number"},"y":{"type":"number"},"width":{"type":"number","minimum":0},"height":{"type":"number","minimum":0},' +
    '"parent":{"type":"string"},"parent_mode":{"type":"string","enum":["explicit","selected","selected_parent","root"],"default":"explicit"}},' +
    '"required":["file","component"],"additionalProperties":false}', False);
  AddTool(Result, 'form_component_create',
    'Fügt eine Komponentenklasse über IOTAFormEditor.CreateComponent ein. Für DFM/FMX bevorzugen; Parent explizit oder aus Auswahl. Speichert nicht.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"class_name":{"type":"string","minLength":1},"name":{"type":"string"},' +
    '"parent":{"type":"string"},"parent_mode":{"type":"string","enum":["explicit","selected","selected_parent","root"],"default":"selected"},' +
    '"x":{"type":"integer","minimum":-1,"maximum":2147483647,"default":-1},"y":{"type":"integer","minimum":-1,"maximum":2147483647,"default":-1},' +
    '"width":{"type":"integer","minimum":-1,"maximum":2147483647,"default":-1},' +
    '"height":{"type":"integer","minimum":-1,"maximum":2147483647,"default":-1},"select":{"type":"boolean","default":true}},' +
    '"required":["file","class_name"],"additionalProperties":false}', False);
  AddTool(Result, 'form_component_delete',
    'Löscht eine benannte Komponente samt untergeordneten Komponenten nativ im Designer. Für DFM/FMX bevorzugen; speichert nicht.',
    '{"type":"object","properties":{"file":{"type":"string","minLength":1},"component":{"type":"string","minLength":1}},' +
    '"required":["file","component"],"additionalProperties":false}', False);
  AddTool(Result, 'form_palette_list', 'Liest registrierte Komponenten und Kategorien der IDE-Palette; optional auch momentan nicht verfügbare Einträge.',
    '{"type":"object","properties":{"query":{"type":"string","default":""},"category":{"type":"string","default":""},' +
    '"include_unavailable":{"type":"boolean","default":false},"maximum_results":{"type":"integer","minimum":1,"maximum":4096,"default":500}},' +
    '"additionalProperties":false}', True);
  AddTool(Result, 'ide_images_list',
    'Liest PNG-Bilder der Komponentenpalette oder der IDE-Aktionsliste. query filtert qualifizierte Klassen- und Aktionsnamen sowie Titel.',
    '{"type":"object","properties":{"source":{"type":"string","enum":["palette","actions"]},"query":{"type":"string","default":""},' +
    '"maximum_results":{"type":"integer","minimum":1,"maximum":32,"default":10}},"required":["source"],"additionalProperties":false}', True);
  AddTool(Result, 'debugger_processes_list', 'Listet Prozesse über den aktuell gewählten IDE-Debugger auf; remote_host wählt den Remote-Rechner.',
    '{"type":"object","properties":{"remote_host":{"type":"string","maxLength":1024,"default":""},' +
    '"maximum_processes":{"type":"integer","minimum":1,"maximum":1000,"default":200}},"additionalProperties":false}', True);
  AddTool(Result, 'debugger_process_load', 'Lädt eine ausführbare Datei mit dem aktuellen IDE-Debugger; Prozessstart anschließend mit debugger_status prüfen.',
    '{"type":"object","properties":{"executable":{"type":"string","minLength":1,"maxLength":32767},' +
    '"arguments":{"type":"string","maxLength":32767,"default":""},"remote_host":{"type":"string","maxLength":1024,"default":""}},' +
    '"required":["executable"],"additionalProperties":false}', False);
  AddTool(Result, 'debugger_process_attach', 'Verbindet den aktuellen IDE-Debugger mit einer gelisteten Prozess-ID; remote_host muss zur Prozessliste passen.',
    '{"type":"object","properties":{"process_id":{"type":"integer","minimum":1,"maximum":2147483647},' +
    '"pause_after_attach":{"type":"boolean","default":true},"detach_on_reset":{"type":"boolean","default":true},' +
    '"remote_host":{"type":"string","maxLength":1024,"default":""}},"required":["process_id"],"additionalProperties":false}', False);
  AddTool(Result, 'debugger_status', 'Liest den Debuggerstatus einschließlich aktueller Prozesse und Threads.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'debugger_cursor_expression', 'Liest den markierten Ausdruck oder einen einfachen Delphi-Zugriff am Cursor im aktiven Quelleditor.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'debugger_evaluate', 'Wertet einen Ausdruck im angehaltenen Debuggerthread aus; verzögerte Ergebnisse über debugger_evaluation_status lesen.',
    '{"type":"object","properties":{"expression":{"type":"string","minLength":1},"use_cursor":{"type":"boolean"},' +
    '"process_id":{"type":"integer","minimum":0,"maximum":4294967295},"thread_id":{"type":"integer","minimum":0,"maximum":4294967295},' +
    '"side_effects":{"type":"string","enum":["none","properties","all"],"default":"none"},"format_specifiers":{"type":"string"},' +
    '"source_file":{"type":"string","minLength":1},"line":{"type":"integer","minimum":1,"maximum":2147483647},' +
    '"maximum_characters":{"type":"integer","minimum":1,"maximum":65536,"default":4096},' +
    '"timeout_ms":{"type":"integer","minimum":100,"maximum":30000,"default":5000}},' +
    '"anyOf":[{"required":["expression"]},{"required":["use_cursor"],"properties":{"use_cursor":{"const":true}}}],"additionalProperties":false}', False);
  AddTool(Result, 'debugger_modify', 'Prüft einen beschreibbaren Ausdruck ohne Seiteneffekte und weist im selben Debuggerthread einen neuen Wert zu.',
    '{"type":"object","properties":{"expression":{"type":"string","minLength":1},"use_cursor":{"type":"boolean"},' +
    '"value":{"type":"string","minLength":1},"process_id":{"type":"integer","minimum":0,"maximum":4294967295},' +
    '"thread_id":{"type":"integer","minimum":0,"maximum":4294967295},"side_effects":{"type":"string","enum":["none"],"default":"none"},' +
    '"format_specifiers":{"type":"string"},"source_file":{"type":"string","minLength":1},' +
    '"line":{"type":"integer","minimum":1,"maximum":2147483647},"maximum_characters":{"type":"integer","minimum":1,"maximum":65536,"default":4096},' +
    '"timeout_ms":{"type":"integer","minimum":100,"maximum":30000,"default":5000}},"required":["value"],' +
    '"anyOf":[{"required":["expression"]},{"required":["use_cursor"],"properties":{"use_cursor":{"const":true}}}],"additionalProperties":false}', False);
  AddTool(Result, 'debugger_evaluation_status', 'Liest Status und Ergebnis einer zuvor gestarteten Debuggerauswertung oder Wertzuweisung.',
    '{"type":"object","properties":{"request_id":{"type":"string","minLength":1}},"required":["request_id"],"additionalProperties":false}', True);
  AddTool(Result, 'debugger_expression_ui', 'Ruft AddWatch, AddWatchAtCursor, EvaluateModify oder InspectAtCursor auf; request_id fragt nur den Status ab.',
    '{"type":"object","properties":{"action":{"type":"string","enum":["add_watch","watch_at_cursor","evaluate_modify","inspect_at_cursor"]},' +
    '"request_id":{"type":"string","minLength":1}},"oneOf":[{"required":["action"]},{"required":["request_id"]}],"additionalProperties":false}', False);
  AddTool(Result, 'breakpoints_list', 'Listet Quellhaltepunkte mit Datei, Zeile, Bedingung und Aktivierung.',
    '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'breakpoint_set', 'Erstellt oder aktualisiert einen Quellhaltepunkt im geöffneten Workspace.',
    '{"type":"object","properties":{"file":{"type":"string"},"line":{"type":"integer","minimum":1},"enabled":{"type":"boolean"},' +
    '"condition":{"type":"string"},"pass_count":{"type":"integer","minimum":0}},"required":["file","line"],"additionalProperties":false}', False);
  AddTool(Result, 'breakpoint_remove', 'Entfernt Quellhaltepunkte an der angegebenen Datei und Zeile.',
    '{"type":"object","properties":{"file":{"type":"string"},"line":{"type":"integer","minimum":1}},' +
    '"required":["file","line"],"additionalProperties":false}', False);
  AddTool(Result, 'debugger_control', 'Pausiert, setzt fort, führt Einzelschritte aus oder trennt mit detach den aktuellen Debuggerprozess.',
    '{"type":"object","properties":{"action":{"type":"string","enum":["pause","continue","step_into","step_over","step_out","detach"]}},' +
    '"required":["action"],"additionalProperties":false}', False);
  AddTool(Result, 'ui_window_inspect', 'Erfasst ein konkretes lokales Windows-Fenster mit Controls und kurzlebigem Snapshot für Eingaben und Klicks.',
    '{"type":"object","properties":{"window_handle":{"type":"string","pattern":"^0x[0-9A-Fa-f]{1,16}$","maxLength":18},' +
    '"maximum_controls":{"type":"integer","minimum":0,"maximum":500,"default":200},' +
    '"timeout_ms":{"type":"integer","minimum":50,"maximum":2000,"default":1000}},"required":["window_handle"],"additionalProperties":false}', True);
  AddTool(Result, 'ui_send_keys', 'Sendet einen Tastendruck oder ein Tastenkürzel an ein bestätigtes lokales Fenster oder ausdrücklich global.',
    '{"type":"object","properties":{"target":{"type":"string","enum":["window","system"]},' +
    '"snapshot_token":{"type":"string","minLength":1,"maxLength":128},' +
    '"keys":{"type":"array","minItems":1,"maxItems":5,"items":{"type":"string","minLength":1,"maxLength":24}}},' +
    '"required":["target","keys"],"oneOf":[{"properties":{"target":{"const":"window"}},"required":["snapshot_token"]},' +
    '{"properties":{"target":{"const":"system"}},"not":{"required":["snapshot_token"]}}],"additionalProperties":false}', False);
  AddTool(Result, 'ui_control_click', 'Reiht BM_CLICK für einen erfassten lokalen Button ein; handled bleibt unbekannt.',
    '{"type":"object","properties":{"snapshot_token":{"type":"string","minLength":1,"maxLength":128},' +
    '"control_handle":{"type":"string","pattern":"^0x[0-9A-Fa-f]{1,16}$","maxLength":18}},' +
    '"required":["snapshot_token","control_handle"],"additionalProperties":false}', False);
  AddTool(Result, 'clients_registration_status', 'Prüft erkannte KI-Clients, Konfigurationspfade und DAI-Registrierungen ohne Tokenausgabe.',
    '{"type":"object","properties":{"client":{"type":"string"}},"additionalProperties":false}', True);
  AddTool(Result, 'clients_register', 'Registriert DAI für einen Client oder alle erkannten unterstützten Clients. Fremde Einträge bleiben erhalten.',
    '{"type":"object","properties":{"client":{"type":"string"}},"additionalProperties":false}', False);
  AddTool(Result, 'clients_unregister', 'Entfernt ausschließlich unveränderte, von DAI verwaltete KI-Client-Einträge.',
    '{"type":"object","properties":{"client":{"type":"string"}},"additionalProperties":false}', False);
  AddTool(Result, 'codex_registration_status', 'Prüft DAI-Einträge unter .codex und .agents.', '{"type":"object","additionalProperties":false}', True);
  AddTool(Result, 'codex_register', 'Registriert den DAI-MCP-Server und den Delphi-Skill für Codex.', '{"type":"object","additionalProperties":false}', False);
  AddTool(Result, 'codex_unregister', 'Entfernt ausschließlich die von DAI verwalteten Codex- und Skill-Einträge.', '{"type":"object","additionalProperties":false}', False);
  AddTool(
    Result,
    'msbuild_execute',
    'Ruft eine bekannte MSBuild.exe direkt und ohne Shell-Interpretation auf. ' +
    'Jeder Aufruf erfordert eine Einmalfreigabe in der IDE.',
    '{"type":"object","properties":{"executable":{"type":"string"},"arguments":{"type":"array","items":{"type":"string"}},' +
    '"working_directory":{"type":"string"},"timeout_ms":{"type":"integer","minimum":1000,"maximum":1800000},' +
    '"output_codepage":{"type":"integer","minimum":0,"maximum":65535,"default":0,"description":"0: Windows-OEM; BOM wird erkannt."}},"additionalProperties":false}',
    False
  );
  AddTool(
    Result,
    'dcc32_execute',
    'Ruft %BDS%\\bin\\dcc32.exe direkt und ohne Shell-Interpretation auf. ' +
    'Jeder Aufruf erfordert eine Einmalfreigabe in der IDE.',
    '{"type":"object","properties":{"arguments":{"type":"array","items":{"type":"string"}},"working_directory":{"type":"string"},' +
    '"timeout_ms":{"type":"integer","minimum":1000,"maximum":1800000},' +
    '"output_codepage":{"type":"integer","minimum":0,"maximum":65535,"default":0,"description":"0: Windows-OEM; BOM wird erkannt."}},"additionalProperties":false}',
    False
  );
end;

end.
