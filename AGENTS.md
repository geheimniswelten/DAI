# Projektregeln

## Delphi-Builds

- Projektoptionen für Package und Bridge in der jeweiligen DPROJ pflegen. Dazu gehören die Such- und Ausgabepfade, Defines und Werte für Debug und Release.
- Reguläre externe Builds über `BuildHelper/Build.ps1` ausführen. Für ein einzelnes Projekt `BuildHelper/DelphiCompileHelper.exe` mit dessen DPROJ verwenden. Der Helper richtet mit `rsvars.bat` die Umgebung der gewählten Delphi-Version ein und startet MSBuild mit der Projektdatei.
- Eigene Aufrufe von `MSBuild.exe` oder `dcc*.exe` sowie projektbezogene `/p:`-Overrides auf gezielte Diagnosen und isolierte Tests beschränken, die sie erfordern.

## DAI-Version

- Maßgeblich ist der letzte Git-Commit (`HEAD`). Vergleiche vor Änderungen an DAI die aktuelle `CDAIVersion` in `Source/h5u.DAI.Consts.pas` mit der Version in `HEAD`.
- Wenn eine Änderung einen neuen DAI-Stand eröffnet und beide Versionen noch übereinstimmen, erhöhe die Version einmal für diesen Stand. Aktualisiere dabei den Changelog und die übrigen Stellen, die dieselbe Versionsnummer führen.
- Ist die Version gegenüber `HEAD` bereits erhöht, behalte sie für alle weiteren Änderungen bis zum nächsten Commit dieses Stands bei. Änderungen im Git-Index zählen erst nach dem Commit zu `HEAD`.

## Arbeitsordner bereinigen

Der Ordner `Work/` im Projektstamm dient als Ablage für temporäre Dateien.

- Prüfe den Arbeitsordner zu Beginn und zum Abschluss jeder Aufgabe.
- Entferne zum Abschluss die für diese Aufgabe erzeugten Zwischenstände, sobald sie entbehrlich sind. Dazu gehören regenerierbare Testprofile, Build-Ausgaben und Caches.
- Entferne bei der Prüfung eindeutig temporäre Überreste abgeschlossener Aufgaben, wenn ihre jüngste Änderung mindestens 14 Tage zurückliegt. Prüfe bei Ordnern auch das Änderungsdatum ihrer Inhalte.
- Bewahre Zwischenstände auf, die für die Fortsetzung eines Chats gebraucht werden. Ein abgeschlossener Antwortzug und das Alter dieser Dateien sind allein kein Grund zum Löschen.
- Bewahre außerdem benötigte Skripte, referenzierte Testbelege, auszuliefernde Ergebnisse und Nutzerdaten auf. Kläre die Zuordnung unklarer Dateien vor dem Löschen.
- Prüfe vor einer rekursiven Bereinigung, dass der aufgelöste Zielpfad im Arbeitsordner liegt. Behandle Verzeichnisverknüpfungen als einzelne Einträge.
