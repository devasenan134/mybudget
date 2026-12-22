# Keep financial data on the device

MyBudget v1 serves one person on one phone, so the app connects directly to SimpleFin Bridge and stores imported financial data and user edits on the device. This supports the chosen scope without a MyBudget login or cross-device sync. Reinstalling the app or moving to another phone starts a fresh setup, with a new import and no restoration of earlier category edits or confirmed matches.

Update (0.10.0): the user can now carry everything to a new phone with Settings › Back up data and Restore from backup. The backup is a JSON file the user shares on purpose, like the CSV export, and MyBudget never uploads it. It is not encrypted, and it never holds the SimpleFin access URL, which stays in secure storage, so SimpleFin is connected again after a restore. Android's automatic backup stays off (`allowBackup="false"`).
