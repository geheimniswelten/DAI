# DAI aus der Release-ZIP installieren

1. Entpacke die ganze ZIP-Datei in ein Verzeichnis, in dem DAI bleiben soll.
2. Schließe die betreffende Delphi-IDE und starte `Register-DAI.cmd` aus dem entpackten Verzeichnis.
3. Wähle für die passende BPL die Delphi-Version, IDE-Architektur und das Registry-Profil. Klicke **Registrieren** oder **Aktualisieren**.
4. Öffne Delphi wieder. Registriere bei Bedarf die KI-Clients über die DAI-Optionen.

`Register-DAI.cmd` startet `DelphiRegisterHelper.exe` mit den enthaltenen BPLs. Die Übersicht zeigt Status und Pfad pro BPL und Profil.
**Aktualisieren** kann eine gleichnamige Registrierung an einem alten Pfad ersetzen. **Deregistrieren** entfernt den Eintrag aus dem gewählten IDE-Profil.
Der Dialog arbeitet mit der Registry des aktuellen Windows-Benutzers. Funktion, Aufrufparameter, Quelle und Updates stehen in der mitgelieferten
`DelphiCompileHelper-ReadMe.md`.

`Win32` und `Win64` richten sich nach der Architektur von Delphi selbst. Ein Win64-Anwendungsprojekt in der 32-Bit-IDE benötigt weiterhin das Win32-Package. Die Bridge `DAI.McpBridge.exe` bleibt jeweils neben der BPL.
