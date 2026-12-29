# TODO – Signaturen für DAI-Berechtigungen

**Planungsstand.** DAI 1.2.44 schützt die Dateien gegen Öffnen und Ändern über die Dateiwerkzeuge. Eine gültig formatierte Berechtigungsdatei wird weiterhin ohne Signaturprüfung gelesen. Die folgenden Punkte beschreiben das geplante Verhalten.

## Was geschützt werden soll

- Die Berechtigungsdatei bleibt bei der zugehörigen Projekt- oder Projektgruppendatei. Mehrere Windows-Benutzer können ihre Zustimmung zum gleichen Berechtigungssatz unabhängig voneinander hinterlegen.
- Auch die globalen DAI-Standardrechte des jeweiligen Delphi-Profils in `HKCU\Software\Embarcadero\BDS\<Profil>\DAI\PermissionsV2` werden geprüft. Die Prüfung umfasst alle sicherheitsrelevanten Standardwerte, die den Geltungsbereich einer Freigabe bestimmen.
- Zu berücksichtigen sind auch `permission_group` und `ignored_group_checks` sowie die lokal im Delphi-Profil gespeicherten Verzeichnisfreigaben und Gruppenzuordnungen unter `PermissionsV2\Workspace`. Werden Verzeichnisregeln später in eine portable Datei verschoben, benötigen auch diese Regeln vor der Übernahme eine Bestätigung.
- Der Vertrauensanker und die Auswahl des Prüfverfahrens liegen außerhalb der zu prüfenden Konfiguration. Ein Projekt darf sich weder den vertrauenswürdigen Schlüssel noch einen schwächeren Prüfmodus selbst vorgeben.

## Laden und bestätigen

1. Zunächst gelten die eingebauten DAI-Vorgaben. Für die veränderlichen Berechtigungen ist das **Nachfragen**. Erst nach Prüfung dürfen die globalen Einstellungen des Delphi-Profils diese Vorgaben ersetzen.
2. Bis zu einer gültigen Bestätigung des Projekts gelten die geprüften globalen Vorgaben. Fehlt eine Projektdatei, bleibt es bei diesen Vorgaben. Eine fehlende oder ungültige Bestätigung darf selbst keine Freigabe bewirken.
3. Fehlt die passende Signatur oder stimmt sie nicht mehr, zeigt DAI vor der Übernahme in der IDE die Herkunft, den Geltungsbereich, die bisherigen und die angebotenen Rechte. Erweiterten Zugriff besonders hervorheben. Die Entscheidung bleibt beim Menschen. Ein MCP-Aufruf darf die Abfrage weder beantworten noch umgehen.
4. Bei **Übernehmen** die angezeigte Fassung erneut vergleichen. Nur den tatsächlich geprüften Stand bestätigen und die eigene Signatur ergänzen oder aktualisieren. Bei einer zwischenzeitlichen Änderung erneut prüfen. Bei **Ablehnen**, Abbruch oder einem Fehler gelten die Vorgaben weiter. Es gibt keine automatische Nachsignierung beim Öffnen, bei einer einzelnen Zugriffsfreigabe oder beim Speichern anderer Optionen.
5. Alte, unsignierte Dateien benötigen dieselbe ausdrückliche Bestätigung. Beschädigte Dateien, doppelte Schlüssel und unbekannte Formate nicht aktivieren oder stillschweigend überschreiben. Abfragen für denselben Stand zusammenfassen und erneute Prüfung über die DAI-Optionen anbieten.

## Was eine Signatur bestätigt

- Version, Verwendungszweck, Geltungsbereich, Projektidentität und alle berechtigungsrelevanten Werte eindeutig und in fester Reihenfolge kodieren. Geerbte und explizite Einstellungen unterscheiden. Formatierung und Reihenfolge der JSON-Felder bleiben ohne Einfluss.
- Die Bestätigungen selbst liegen außerhalb der signierten Nutzdaten. Eine weitere Unterschrift ändert die Rechte nicht. Ändern sich die Rechte, verlieren bisherige Bestätigungen dafür ihre Gültigkeit. Das Bearbeiten einer einzelnen Kategorie darf keine ungeprüften anderen Werte bestätigen.
- Die Zuordnung zum Projekt extern absichern. Eine kopierte Datei darf kein anderes Projekt gleichen Namens freischalten. Für Freigaben, Netzlaufwerke und mehrere Rechner ist eine gemeinsame, lokal überprüfbare Projektidentität zu klären. Gleichzeitige Änderungen und die Wiederherstellung älterer gültiger Freigaben berücksichtigen.

## Offene Entscheidungen

| Einsatz | Zu klären |
| --- | --- |
| Ein Windows-Benutzer | Persönlicher Schlüssel im Windows-Schlüsselspeicher oder ein separat mit DPAPI geschütztes Geheimnis für einen Authentifizierungscode. Geltung über mehrere Delphi-Versionen festlegen. |
| Server und RDP | Persönliche Bestätigungen als Ausgangspunkt. Für einen optionalen Computerschlüssel ausdrücklich festlegen, wer damit signieren darf. Bei DPAPI mit Rechnerbindung kann jedes lokale Konto die geschützten Daten entschlüsseln. |
| Mehrere PCs | Persönliche Bestätigungen in derselben Datei oder lokal zugelassene öffentliche Schlüssel. Verteilung, Widerruf, Schlüsselwechsel und Verlust des Profils klären. |

Ein Schlüssel unter demselben Windows-Konto schützt nur begrenzt gegen Programme, die bereits mit den Rechten dieses Kontos laufen. Der Schutz der Dateiwerkzeuge und die Berechtigung zur Ausführung von Programmen bleiben eigenständige Maßnahmen.

Microsoft beschreibt die [CNG-Schlüsselverwaltung](https://learn.microsoft.com/en-us/windows/win32/seccng/key-storage-and-retrieval), den [Benutzer- und Computerkontext von CNG-Schlüsseln](https://learn.microsoft.com/en-us/windows/win32/api/ncrypt/nf-ncrypt-ncryptcreatepersistedkey) und die [Reichweite von CryptProtectData](https://learn.microsoft.com/en-us/windows/win32/api/dpapi/nf-dpapi-cryptprotectdata).
