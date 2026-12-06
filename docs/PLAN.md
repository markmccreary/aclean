# aClean: plan

A free iPhone app for clearing out the camera roll. Months listed newest first; open one, swipe right to keep, left to delete, review, and the marked items go to Recently Deleted. No ads, no accounts, no analytics, no network code. The same idea as Swipewipe and its many copies, built from scratch with an original name and look.

## How it's built

- **Native SwiftUI and PhotoKit, iOS 17 and up, Apple frameworks only.** No third-party code at all, so there is nothing that could phone home. The privacy manifest declares no tracking and no collected data; the App Store label will read "Data Not Collected".
- **Built in the cloud by EAS** because there's no Mac here. EAS builds plain Xcode projects; the `package.json` and `app.json` at the root are only there for EAS. The Xcode project uses folder-synced groups, so adding a Swift file needs no project edit.
- **Tested on every push by GitHub Actions** on a Mac simulator filled with dated sample photos: a UI walk-through grants photo access, swipes, undoes, reviews, confirms iOS's delete prompt and screenshots twelve screens (light and dark). Screenshots are in each run's `screenshots` artifact.
- **Choices live in one JSON file** on the phone (Application Support, file protection on). Nothing is deleted until the user taps Delete in the review screen and confirms iOS's own prompt; deleted items sit in Recently Deleted for 30 days.

## What's in v1

1. A plain welcome screen: icon, name, one line, Get Started.
2. Library tab: lifetime stats (percent of the camera roll reviewed, space freed, items deleted, months done), then every month grouped by year, with a progress ring per month and a red count of items waiting to be deleted.
3. Albums tab, like Photos: your albums as tiles; Favorites, Recently Added, Screenshots, Screen Recordings, Videos, Selfies, Live Photos, Portrait and the other built-in collections as rows. Each opens into months. Shared albums, People and Places are left out: iOS doesn't let other apps delete from shared albums or read People, and place names need the internet.
4. Swipe deck: drag or buttons, KEEP and DELETE stamps, haptic at the threshold, undo, videos play on tap, the date and badges (favorite, screenshot, Live Photo) on each card.
5. Review grid: tap to save anything after all; one Delete button for the month.
6. Settings: iCloud downloads toggle (off by default), reset progress, a running "deleted so far" and "space freed".

## Decisions (recommended answer first)

1. **Name: aClean** (the owner's pick: the "a" is for the Naval Academy's alpha inspection, when you clean the room top to bottom). No App Store app is named exactly "aClean"; fallback store name "aClean: Camera Roll". Internal names (bundle ID `me.mccreary.shopvac`, Xcode target, EAS slug) are invisible to users and stay.
2. **Bundle ID `me.mccreary.shopvac`**, under your personal Apple team. Recommend yes; it can't change after the first App Store upload. Internal names (Xcode target, folders, EAS slug) still say RollCall; renaming them is cosmetic.
3. **iCloud photos.** Off by default, so the app never causes network traffic, as you asked. With "Optimize iPhone Storage" on, older photos may look soft until you flip the toggle. Recommend leaving it off by default.
4. **Public GitHub repo**, MIT license: decided. The support and privacy pages are served from `docs/` by GitHub Pages.

## Icon

A flat shop vac generated with Higgsfield (Recraft V4.1, vector), with dark and tinted versions recolored from the same SVG (`docs/icon-source.svg`).

## Steps that need you

1. Install a test build on your iPhone (one command, Apple sign-in, about 5 minutes).
2. For the App Store: create the app record in App Store Connect and answer the privacy questions ("Data Not Collected").

## 1.1: iPhone Duo

Built with Xcode 27.1 (EAS image `macos-tahoe-26.6-xcode-27.1`), so the app runs edge to edge on iPhone Duo. On a wide screen the Library becomes months beside the deck (NavigationSplitView), tabs use the sidebar placement, the card keeps photo proportions, and throws scale with screen width. CI (`duo.yml`) tours the folded outer display on the iPhone Duo simulator. The unfolded inner display can't be tested headless: unfolding is a Device Hub control, and `simctl io screenConfig` power or geometry changes crash or are refused. Check it by hand on a Mac or a real Duo before shipping 1.1.

## After v1

On This Day view, a "biggest videos first" sort, duplicate and near-duplicate grouping (on-device Vision), a home-screen widget showing what's left, iPad layout.
