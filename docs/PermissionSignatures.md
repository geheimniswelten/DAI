# Berechtigungen bestätigen

Ab 1.2.45 speichert DAI die Bestätigung einer Berechtigung lokal unter `HKCU\Software\DelphiAI\DAI`.
Sie gilt für das Windows-Konto in allen Delphi-Versionen, Registry-Profilen und beiden IDE-Architekturen.
Die Freigaben liegen damit außerhalb der versionsabhängigen BDS-Schlüssel. DAI braucht zum Bestätigen einer Datei
nur Lesezugriff. Erst das Bearbeiten von Projektberechtigungen in der IDE schreibt in die Datei.

## Was die IDE fragt

Beim ersten Laden eines bisher unbekannten oder geänderten Berechtigungssatzes zeigt DAI Quelle, Geltungsbereich
und angeforderte Rechte. Dauerhafte Freigaben sind mit `(!)` markiert. „Ablehnen“ ist vorausgewählt.
Ein Klick auf „Übernehmen und lokal bestätigen“ bestätigt die angezeigte Fassung. Bei einer Ablehnung gilt für die
betroffenen veränderlichen Rechte „Nachfragen“. Eine unlesbare oder abgelehnte Projektdatei erbt auch kein globales
„Immer“. Ohne Projektdatei greift die reguläre Vererbung. Der Dialog ist vor den DAI-Fensterwerkzeugen geschützt.

DAI merkt sich abgelehnte Fassungen bis zum erneuten Öffnen der DAI-Optionen oder zum Ende des IDE-Laufs.
Wenn ein Hintergrundaufruf die Entscheidung benötigt, gelten bis zur Prüfung in der IDE die sicheren Vorgaben.
Einzelne Werkzeugfreigaben und das Speichern anderer Optionen können abgelehnte Rechte nicht mitbestätigen.

## Speicherorte und Gültigkeit

- `*.dai.permissions.json` bleibt bei Projekt oder Gruppe und kann in Git eingecheckt werden. Der lokale Nachweis bindet den vollständigen
  JSON-Inhalt einschließlich Gruppenverweis und Ausnahmen an den vollständigen Pfad der Berechtigungsdatei.
  Zusätzliche Leerzeichen und Zeilenumbrüche außerhalb von Zeichenketten verändern die Prüfung nicht.
  Beim Verschieben, Umbenennen oder Kopieren an einen anderen Ort ist eine neue Bestätigung erforderlich.
- In `PermissionsV2` liegen die globalen Standardrechte. `PermissionsV2\Workspace` enthält Verzeichnisregeln und Gruppenzuordnungen.
  `PermissionsV2\Directories` enthält zusätzliche Leseverzeichnisse sowie die Regeln zum Lesen und Folgen von Verzeichnislinks.
  Bei der ersten Einrichtung bietet DAI vorhandene Werte des bisherigen Delphi-Profils zur Übernahme an.
- Die Werte `PolicyProof_*` unter `HKCU\Software\DelphiAI\DAI` enthalten mit Windows-DPAPI geschützte SHA-256-Prüfwerte.
  Die Eingabe bindet Formatversion, Verwendungszweck, Geltungsbereich und Inhalt über Längenfelder zusammen.
  Jedes Windows-Konto bestätigt dieselbe Projektdatei für sich. Auf einem neuen Rechner kann eine neue Bestätigung nötig sein.
  Eine Bestätigung setzt ein verfügbares Windows-Benutzerprofil voraus.
- DAI prüft beim Lesen den angezeigten Stand erneut. Nach einer Änderung gilt die bisherige Bestätigung für die neue Fassung nicht mehr.
  Ein Nutzer mit Schreibzugriff auf Dateien und Registry sowie ein Programm unter demselben Konto können den lokalen Vertrauensspeicher verändern.

## Letzte erfolgreiche Prüfung

Ab 1.2.46 steht neben jedem `PolicyProof_<Hash>` unter `HKCU\Software\DelphiAI\DAI` ein
`PolicyLastUsed_<Hash>` mit demselben Namensende. Der Zeichenfolgenwert enthält das lokale Datum
im Format `JJJJ-MM-TT`. DAI setzt es beim Bestätigen und aktualisiert es bei der ersten erfolgreichen
Prüfung an einem anderen Tag. Das gilt auch für globale Regeln und Gruppen. Ein abgelehnter oder
ungültiger Nachweis erhält kein neues Datum.

Das Datum dient nur der Übersicht. Fehlt es bei einer älteren Bestätigung, ergänzt DAI es bei der
nächsten erfolgreichen Prüfung. Die Prüfung bleibt auch ohne Schreibzugriff auf das Datum möglich.
Die Freigabe läuft nicht automatisch ab.

Zum späteren Aufräumen können die beiden zusammengehörigen Werte eines ungenutzten Nachweises
gemeinsam entfernt werden. Bei der nächsten Verwendung der zugehörigen Regel ist eine neue
Bestätigung erforderlich. Die Berechtigungsdatei selbst und die unter `PermissionsV2` gespeicherten
Regeln bleiben dabei erhalten.

Die [Windows-Dokumentation zu CryptProtectData](https://learn.microsoft.com/en-us/windows/win32/api/dpapi/nf-dpapi-cryptprotectdata)
beschreibt die Bindung an das Benutzerkonto.
