# Keeping the helper installed

The Mac uses the helper’s receipt to recognize previously imported records and verify ownership before deleting an iPhone. An erased Simulator can keep its name and UDID. The registry on the Mac alone cannot distinguish that case. The dated result on the iPhone is only for display.

Leave the Home Screen layout to the user. Xcode 27.3 exposes no option for placing a single installed app only in the App Library in the help for `simctl install` or `simctl ui`. Automating the Home Screen would depend on the current page, localized menu labels and an action next to app deletion. A user who wants a clean Home Screen can use [Apple’s Remove from Home Screen option](https://support.apple.com/guide/iphone/remove-or-delete-apps-iph248b543ca/ios).

## What we verified

One disposable iPhone 17, iOS 27.3 (24C64), Xcode 27.3, English. The profile contained one contact. A separate UI test drove the system menus for this experiment. The installer does not perform these steps.

1. Install the profile in an isolated registry. Record the UDID and compare the contact in Contacts and an independent app.
2. On the Home Screen, touch and hold Somebody. Choose **Remove App**. Check the alert names **Somebody** and select **Remove from Home Screen**. If that choice is unavailable, cancel. Never select **Delete App**.
3. Confirm the helper is still installed and its receipt is byte-identical. Edit the test contact’s nickname in the independent app. Recheck the same profile on the same iPhone. The CLI returned `partial` and the independent app still saw the edit.
4. Restore the original nickname and recheck. The CLI returned `ready` with the same UDID and unchanged receipt. Launching the helper by bundle ID displayed the saved result. The icon remained off the Home Screen.
5. Install the same helper bundle over the existing app with `simctl install`. The receipt survived. A further check returned `ready` and the icon stayed off the two Home Screen pages inspected.
6. Preview removal by UDID and confirm deletion of the disposable iPhone. The ownership check succeeded, the saved profile stayed unchanged and the Simulator inventory returned to its initial state.

This checks a repeat deployment of the same bundle on one runtime. Recheck the menu and icon behavior on other iOS versions and after upgrading the helper before relying on them.
