# DelphiCompileHelper und DelphiRegisterHelper – Kurzanleitung für KI-Assistenten

`DelphiCompileHelper.exe` ist ein portables Windows-Kommandozeilenwerkzeug zum Kompilieren von Delphi-Projekten. Es erkennt installierte Delphi-Versionen und startet MSBuild mit der passenden Delphi-Umgebung. `DelphiRegisterHelper.exe` ist die ergänzende Windows-Oberfläche zur manuellen Verwaltung von DesignTime-Packages.

Beide EXE-Dateien funktionieren eigenständig und können einzeln in andere Projekte kopiert werden, zum Beispiel ins Projektverzeichnis oder nach `tools`. Diese gemeinsame ReadMe kann optional danebenliegen. Auf dem ausführenden Rechner müssen eine passende Delphi-Installation (für MSBuild ab Delphi 2007) und die benötigten Projektabhängigkeiten vorhanden sein.

## Aufbau des Quellrepositories

Die gemeinsame Anleitung bleibt im Hauptverzeichnis. Die Projekte liegen getrennt:

- `DelphiCompileHelper/DelphiCompileHelper.dproj`: Konsolenprojekt; die EXE liegt nach dem Build unter `DelphiCompileHelper/DelphiCompileHelper.exe`.
- `DelphiRegisterHelper/DelphiRegisterHelper.dproj`: VCL-Projekt; die EXE liegt nach Release/Win32 unter `DelphiRegisterHelper/build/Win32/Release/DelphiRegisterHelper.exe`.
- Die gemeinsamen Units für IDE-Erkennung und Package-Verwaltung liegen in `DelphiCompileHelper/` und werden von beiden Projekten verwendet.

## DelphiCompileHelper verwenden

PowerShell-Beispiele aus dem Verzeichnis der EXE; Projektpfad, Plattform und Konfiguration an das Zielprojekt anpassen:

```powershell
.\DelphiCompileHelper.exe -Help
.\DelphiCompileHelper.exe -List
.\DelphiCompileHelper.exe -Configs "MeinProjekt.dproj"
.\DelphiCompileHelper.exe -Platforms "MeinProjekt.dproj"
.\DelphiCompileHelper.exe -ActiveConfig "MeinProjekt.dproj"

.\DelphiCompileHelper.exe -Compile Project -P Win32 -C Release "MeinProjekt.dproj" /t:Build /verbosity:minimal
$LASTEXITCODE
```

- `Project` wählt anhand der gespeicherten `ProjectVersion` die nächstpassende installierte Delphi-Version. `Newest` wählt die neueste installierte Version. Für eine feste Auswahl einen Namen aus `-List` verwenden, etwa `13.x`.
- `-P`/`-Platform` bestimmt die Zielplattform, `-C`/`-Config` die Build-Konfiguration. Ohne diese Angaben gelten die gespeicherten DPROJ-Vorgaben. Verfügbare Werte vorher mit `-Platforms` und `-Configs` abfragen.
- Helper-Optionen stehen **vor** der Projektdatei. Alle Argumente **danach** gehen an MSBuild; `/t:Build` fordert einen vollständigen Build an. Pfade mit Leerzeichen in Anführungszeichen setzen.
- Statt `.dproj` sind auch `.dpr` und `.dpk` möglich, sofern daneben die gleichnamige `.dproj` liegt.
- MSBuild-Ausgabe und Exitcode werden durchgereicht: `0` bedeutet Erfolg. Eigene Aufruf-/Parameterfehler liefern `2`, Start-/Laufzeitfehler `1`; MSBuild-Fehler werden unverändert durchgereicht. Eine anschließende Registrierung kann nach erfolgreichem Build noch fehlschlagen. In PowerShell direkt nach dem Aufruf `$LASTEXITCODE` prüfen.

Der Helper liest den gespeicherten Projektstand; ungespeicherte IDE-Puffer werden nicht berücksichtigt. Ohne Package-Befehl ändert er selbst weder DPROJ noch Registry. Mit `-Register`/`-Unregister` werden die gewählten Package-Einträge unter HKCU geändert; `-DryRun` zeigt nur die Vorschau. Der gestartete Build erzeugt bzw. aktualisiert die üblichen Build-Dateien. Vorher offene Delphi-IDE und ungespeicherte Änderungen prüfen; vorhandene Benutzeränderungen nicht ungefragt speichern oder verwerfen.

## Umgebung vor dem Build synchronisieren

Ab Delphi XE prueft und aktualisiert der Helper vor einem Build standardmaessig `environment.proj` und `EnvOptions.proj` unter `%APPDATA%\Embarcadero\<Profil>\<IDE-Version>`. Private Umgebungsvariablen und Delphi-Bibliothekspfade werden aus den vorhandenen Registry-Daten des gewaehlten IDE-Profils uebernommen. Damit gelten externe Registry-Aenderungen auch dann fuer MSBuild, wenn die IDE danach noch nicht gestartet wurde. `rsvars.bat` liefert weiterhin die Installationsvorgaben; die IDE und `GetItCmd` werden nicht gestartet.

Auf Build-Servern gilt: fehlender Registry-Wert = bisherigen XML-Rueckfallwert behalten; vorhandener leerer Wert = bewusst leeren. Fehlende Exporte werden mit den bekannten Einstellungen neu angelegt. Aeltere Exportformate vor Delphi XE bleiben unveraendert. Unveraenderte Dateien werden nicht neu geschrieben; geaenderte Dateien erhalten eine Sicherung mit Endung `.DelphiCompileHelper.bak`.

Zum Abschalten vor der Projektdatei `-NoSyncEnvFiles` oder `-SyncEnvFiles=false` angeben:

```powershell
.\DelphiCompileHelper.exe -Compile 13 -NoSyncEnvFiles -C Release "MeinProjekt.dproj" /t:Build
```

Statusabfragen aktualisieren diese Dateien nicht. Die Tests verwenden isolierte Registry-Zweige und temporaere Exportdateien. Details zur Zuordnung und zu MSBuild-Overrides stehen in der ausfuehrlichen `README.md`.

## Packages

```powershell
.\DelphiCompileHelper.exe -Compile 13 -P Win32 -Register -Profiles BDS "DesignPackage.dproj" /t:Build
.\DelphiCompileHelper.exe -Register -Versions 13 -Profiles BDS -DryRun "C:\Packages\*.bpl"
.\DelphiCompileHelper.exe -IsRegistered "Design370.bpl"
.\DelphiCompileHelper.exe -IsRegistered "C:\Packages\Design370.bpl"
.\DelphiCompileHelper.exe -IsRegistered -C Release "DesignPackage.dproj"
.\DelphiCompileHelper.exe -Unregister -Versions 13 -Profiles BDS -DryRun "Design?*.bpl"
```

`-Versions` und `-Profiles` sind kommasepariert. Versionen: Default `All` kompatible IDEs. Profile: Default `BDS`, bei Abfragen Default `All`. BPL-Architektur und Compiler-Version werden aus der Datei gelesen; kein Versionssuffix im Dateinamen erforderlich. Unterschiedliche Delphi-Versionen benötigen jeweils passend kompilierte BPLs. Die Registrierung und die Oberfläche berücksichtigen auch erst zur Laufzeit erkannte neuere Delphi-Versionen aus `-List`; ein neuer fester Katalogeintrag ist dafür nicht nötig. Das setzt die bisherigen Registry- und BPL-Formatkonventionen voraus. `-P Win32`/`Win64` begrenzt die IDE-Architektur. Nach dem Kompilieren nur bei Erfolg registrieren; alle Helper-Optionen stehen vor der Projektdatei.

Ein reiner Dateiname oder Dateinamenmuster sucht nur in der Registry. Ein vollständiger/relativer Pfad prüft zusätzlich die vorhandene BPL. Projektaufrufe prüfen kompatible DesignTime-BPLs im MSBuild-ausgewerteten Package-Ausgabeverzeichnis. `-Unregister`/`-Deregister` ignoriert den Pfad und entfernt passende Registry-Einträge, auch wenn die BPL fehlt; Dateien werden nicht gelöscht. Änderungen gelten beim nächsten IDE-Start.

## DelphiRegisterHelper verwenden

`DelphiRegisterHelper.exe` bietet die manuelle Registrierung, Aktualisierung und Deregistrierung von DesignTime-BPLs. Sie benötigt die CLI-EXE nicht und führt beim Start noch keine Registrierungsänderung aus.

BPL-Dateien entweder als getrennte Parameter übergeben oder im Programm mit **BPL-Dateien laden…** über den Windows-Dateidialog mehrfach auswählen:

```powershell
.\DelphiRegisterHelper.exe "C:\Packages\Win32\Design370.bpl" "C:\Packages\Win64\Design370.bpl"
```

Die `TControlList` enthält für jede BPL und jede installierte Delphi-Version einen Eintrag; 32-/64-Bit-IDE und Registry-Profile sind jeweils eigene Einträge. Jede Zeile zeigt Dateiname, IDE/Profil, Pfad und Status sowie **Registrieren/Aktualisieren** und **Deregistrieren**. Lange Angaben sind vollständig im Zeilenhinweis lesbar. Nicht kompatible und reine Runtime-Packages können nicht registriert werden. Die Win32-Anwendung kann auch Win64-BPLs prüfen und in x64-IDEs verwalten.

**Registrieren/Aktualisieren** aktiviert das Package im gewählten Profil und kann eine gleichnamige Registrierung an einem alten Pfad ersetzen. **Deregistrieren** entfernt die Registrierung anhand des Dateinamens; die BPL-Datei wird nicht gelöscht. Ein vorhandener Eintrag lässt sich auch entfernen, wenn die Datei inzwischen fehlt. **Alle registrieren** verarbeitet die kompatiblen Zeilen, **Alle deregistrieren** die vorhandenen Einträge der geladenen Dateinamen. **Status aktualisieren** liest IDE-Installationen und Registrierungen erneut.

Änderungen werden in die Package-Registry des aktuellen Benutzers geschrieben und wirken beim nächsten IDE-Start. Die Dateien werden nicht kopiert: Die registrierten BPLs und ihre Abhängigkeiten müssen am angegebenen Speicherort verfügbar bleiben. Das Projekt bindet ein Windows-Manifest mit Common Controls 6, DPI-Unterstützung, langen Pfaden und `asInvoker` ein.

## Quelle und Updates

Originalprojekt, ausführliche Dokumentation und Quellcode: [geheimniswelten/DelphiCompileHelper](https://github.com/geheimniswelten/DelphiCompileHelper).

Das Repository ist derzeit noch nicht öffentlich; der Zugriff erfordert eine entsprechende Berechtigung. Es ist auch die Bezugsquelle für Updates: Falls eine aktuelle EXE bereitgestellt wird, diese verwenden; andernfalls den aktuellen Quellstand beziehen und gemäß der dortigen `README.md` bauen. Anschließend die jeweils kopierte `DelphiCompileHelper.exe` beziehungsweise `DelphiRegisterHelper.exe` und bei Bedarf diese gemeinsame ReadMe im Zielprojekt ersetzen. Bei fehlendem Zugriff den Projektverantwortlichen um eine aktuelle Kopie bitten.
