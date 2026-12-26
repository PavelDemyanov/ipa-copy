# IPA Copy

English · **[Русский](README.md)**

A Mac app that moves apps from your old iPhone to a new one — including apps that are **no longer on the App Store**.

![Main window](docs/main-en.png)

## How to use it

1. Download `IPA-Copy-….dmg` from the [releases page](https://github.com/PavelDemyanov/ipa-copy/releases/latest), open it and drag the app to Applications.
2. Connect both iPhones to your Mac with a cable. Unlock them and tap Trust if asked.
3. IPA Copy shows what’s missing from the new iPhone. Apps that are gone from the App Store are already selected.
4. Click Transfer. If needed, sign in to the Apple ID the apps were purchased with and enter the six-digit code.

If an iPhone already trusts this Mac and Wi‑Fi syncing is on, the cable is optional.

Requires macOS 14 or later, Apple Silicon or Intel. Xcode is not needed.

## Good to know

- **Data inside the apps isn’t transferred.** You get the app itself and sign in to it again. Don’t erase the old iPhone until you’ve checked everything.
- **An app can’t be copied straight off an iPhone:** iOS doesn’t allow it. IPA Copy reads what’s installed on the old phone and downloads it again from Apple using your purchases. That’s why you need the same Apple ID.
- **It won’t always work.** Apple usually keeps serving purchased apps after they’re removed from the App Store, but sometimes it stops. IPA Copy will tell you when that happens.
- On the new iPhone, turn off Offload Unused Apps in App Store settings. Otherwise iOS may remove the app, and there may be no way to get it back.
- TestFlight, enterprise and developer builds can’t be transferred.

Downloaded files are kept on your Mac, so you can reinstall an app even if Apple stops providing it. You can turn this off or delete the copies in Settings. A copy only works with your Apple ID.

## What about my password

- Your password and code are sent only to Apple. IPA Copy has no server of its own and collects no analytics.
- Sign-in is handled by [ipatool](https://github.com/majd/ipatool), an open-source tool bundled with IPA Copy. It keeps your Apple ID and password in your Mac’s Keychain so you aren’t asked every time. Sign Out removes them.
- If you already use ipatool in the terminal, both share the same sign-in. On first launch macOS will ask whether IPA Copy may read that Keychain item.
- On first sign-in, ipatool downloads the files it needs from Apple’s servers and the [Unicorn](https://www.unicorn-engine.org) library from the Python package index (pythonhosted.org).
- To check whether an app is on the App Store, IPA Copy sends Apple the app IDs, without your name or Apple ID.

This is not an official Apple method: use it for your own purchases and at your own risk. Don’t retry a wrong password many times in a row — Apple may temporarily lock your account.

## Build it yourself

```bash
brew install xcodegen
git clone https://github.com/PavelDemyanov/ipa-copy.git && cd ipa-copy
Scripts/fetch-ipatool.sh
xcodegen generate && open IPACopy.xcodeproj
```

`fetch-ipatool.sh` downloads ipatool from its author’s releases and verifies the checksum. No developer account needed.

To see the window without any phones, launch the app with `--demo`.

## License

[MIT](LICENSE). Bundles ipatool, also MIT ([text](Resources/ThirdPartyNotices.txt)).

IPA Copy is not affiliated with Apple. Apple, iPhone, App Store and Mac are trademarks of Apple Inc.
