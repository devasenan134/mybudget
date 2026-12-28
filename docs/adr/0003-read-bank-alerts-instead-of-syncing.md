# Read bank alerts instead of syncing with banks

Until 1.2.1 Margin imported accounts through SimpleFin Bridge. From 1.3.0 it has no bank connection: an Android notification listener reads alerts from the apps and text sender the user selects, and turns them into draft transactions on the phone. SimpleFin kept losing its connection to the banks, and they had to be reconnected about every two days.

## Considered Options

- **Live sync through SimpleFin**: gives posted amounts, history and real balances, but the frequent reconnecting made it unreliable. It also needs a third-party service and a stored access credential.
- **Reading the SMS inbox**: covers only banks that text, and needs a broader permission. Margin reads the chosen sender's notifications instead.

## Consequences

- Alerts give no history and no balance feed. A balance is only as complete as the saved transactions, so accounts have **Set balance** to match the bank.
- Banks word alerts differently and change them without notice. An alert saves by itself only through an auto-add rule the user made. Transfers and payments always wait for review, because a wrong direction or account corrupts two balances.
- Android blocks notification access for apps installed outside a store until the user allows restricted settings. Margin explains the steps but can't do them.
