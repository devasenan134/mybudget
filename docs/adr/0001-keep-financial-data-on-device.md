# Keep financial data on the device

Margin serves one person on one phone. The app stores budget records on-device in SQLite. Android passes notifications to a local listener, and Margin processes only the sources the user selects. Alerts with an amount become draft transactions in an app-private inbox. The notification's text stays with the draft until it is saved or dismissed, so a misread alert can be checked. Text with a security code is never kept. Margin has no login or cross-device sync.

Settings › Automatic backup, off by default, keeps one file up to date where the user chooses. That can be a cloud app, so it is the one way budget data leaves the phone without a tap each time. The user can set a password, which encrypts the file; Margin can't recover it. Android's document picker provides the location, so Margin holds no cloud account.

Settings › Back up data exports an unencrypted JSON file the user shares on purpose. It includes archived bank history and accepted entries. Alert sources, pending drafts and credentials stay outside the backup. After restoring on a new phone, enable Android notification access and select alert sources again. Android automatic backup is off.

A restore first keeps the replaced data on the phone, because Automatic backup then overwrites its single file with the restored data. Undo restore brings it back. The five newest copies are kept for 30 days, and backups leave them out.
