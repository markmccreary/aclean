# Alpha Clean

Clear out your iPhone's camera roll one month at a time. Swipe right to keep, left to delete, review, done.

- Free. No ads, no accounts, no analytics, no in-app purchases.
- Works in airplane mode. The app has no networking code, and the only frameworks it uses are Apple's.
- Nothing is deleted until you confirm, and deleted items stay in Recently Deleted for 30 days.

Support: https://markmccreary.github.io/alphaclean/ · Privacy: https://markmccreary.github.io/alphaclean/privacy.html · License: MIT

## Building

There's no Mac in this setup, so iOS builds run on EAS (Expo's cloud Macs), which builds this plain Xcode project.

```
npx eas-cli build -p ios --profile simulator   # compile check, no signing
npx eas-cli build -p ios --profile preview     # installs on registered iPhones
npx eas-cli build -p ios --profile production  # App Store / TestFlight
```

On a Mac, open `ios/RollCall.xcodeproj` and run.

The app icon was generated with Higgsfield (GPT Image 2.6). The plan and the open decisions are in [docs/PLAN.md](docs/PLAN.md).
