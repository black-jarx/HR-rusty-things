# Staff & Fleet Manager (Flutter, SQLite, Windows x64)

Build: push these files to the root of a GitHub repository, open Actions, then download the
`StaffFleetManager-windows-x64` artifact. Unzip it and run the .exe (keep all files together).
The PC may need the Microsoft Visual C++ Redistributable (x64).

Local build: `flutter create --platforms=windows --project-name staff_fleet_manager .` then `flutter run -d windows`.

Moving old data: in the web app press "Save File", then in this app use Settings > Restore backup.
The database is `fleet.db` in the app's AppData folder.
