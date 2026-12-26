# Google Play Store Listing Kit — PrismGrid 3D

Copy-paste guide for publishing **`com.prismgrid.app`** on Google Play Console.

---

## 1. Visual Assets (Ready to Upload)

| Asset | File | Specs |
| --- | --- | --- |
| App Icon | `godot/assets/icons/playstore_icon_512.png` | `512×512` PNG |
| Feature Graphic | `store_assets/feature_graphic_1024x500.png` | `1024×500` RGB PNG |
| Privacy Policy | `docs/privacy-policy.html` | Host via GitHub Pages (steps below) |

### Enable Live Privacy Policy URL (GitHub Pages — 30 seconds)
1. On GitHub, open **Settings → Pages**.
2. Under **Build and deployment**, set **Source** to **Deploy from a branch**, **Branch** to `main`, and folder to `/docs`.
3. Save. Your live HTTPS URL for Google Play Console will be:
   ```
   https://azaan6260.github.io/shadow_builder/privacy-policy.html
   ```

---

## 2. Store Listing Copy

- **App Name** *(12 / 30 chars)*:
  `PrismGrid 3D`
- **Short Description** *(76 / 80 chars)*:
  `Stack 3D towers without blocking balcony sunlight! Offline shadow puzzle.`
- **Category:** Games → **Puzzle**
- **Tags:** Logic, Puzzle, 3D, Offline, Single player, Casual

### Full Description *(copy-paste directly)*
```text
Build upward. Keep the sunlight flowing. Don't let the neighbors yell!

PrismGrid 3D is a crisp, tactile 3D architectural puzzle game inspired by real "Right to Light" building rules. Lift modular blocks with a hammerhead tower crane, rotate them freely in 3D, and stack every piece onto tight urban plots — without casting shadows onto sunny balconies.

Block a resident's sunlight and they'll immediately yell from their balcony!

KEY FEATURES
• 40 Precision-Crafted Levels — Ultra-tight footprints where every block, angle, and elevation matters, from starter Ray Shafts to Double-Deck Dual Skybridge finales.
• Hollow Blank Blocks — Open steel frames that let 100% of sunlight pass straight through to create Light Tunnels.
• Elevated Two-Tower Skybridges — Span open garden gaps with ultra-thin flat steel decks and stack upper stories right on top.
• Heliostat Solar Mirrors — Rotate rooftop mirrors to bounce golden sunbeams and rescue shaded balconies.
• Real Tower Crane Feel — Select a block to hoist it onto the crane hook, aim with the smooth Rotate Joystick, and drop it with gritty electric winch audio and haptic feedback.
• Daily Architect Challenge — Play a fresh deterministic puzzle every day and build your streak.
• Architect Ranks, Themes & Badges — Earn stars, unlock glass tower themes, and adjust crane speed (Cinematic / Brisk / Express).
• 100% Offline & Ad-Free — Zero ads, zero tracking, zero accounts. All progress stays safely on your device.

CONTROLS
• Tap a block to lift it on the tower crane, then tap any valid pad, block, or skybridge to drop it.
• Drag to orbit the camera and pinch to zoom.
• Slide blocks with the bottom-left D-Pad and rotate freely with the bottom-right Rotate Joystick (free — rotations never cost a move!).
• Stuck? Tap Hint and watch the tower crane execute the optimal move automatically.
```

---

## 3. Recommended Phone Screenshots (Capture 4–6 in Portrait)

Capture straight from the latest Android APK on your phone (Android `Power + Volume Down`), then upload `4–6` clean portrait images:

1. **Title / Home Screen** — Live sunlit 3D city behind the `PRISMGRID 3D` card.
2. **Crane Hoisting a Block** — Select a block so it turns bright cyan and lifts cleanly beneath the tower crane.
3. **Yelling Balcony Moment** — Show a shaded balcony resident yelling with the clear horizontal warning banner and visible shadow trail.
4. **Two-Tower Skybridge Puzzle** — Level 04–07 showing a sleek thin Bridge Plate connecting two towers with blocks stacked above the open gap.
5. **Mirror Rescue Beam** — Level 08+ showing a golden solar mirror beam rescuing a shaded balcony.
6. **Level Complete / Daily Challenge** — Star rating & Architect Rank progression screen.

---

## 4. Play Console Policy Form Answers

- **Ads:** No, my app does not contain ads.
- **App Access:** All functionality is available without special access / login.
- **Data Safety:**
  - Does your app collect or share any of the required user data types? → **No**
  - *(Note: `com.prismgrid.app` declares zero permissions and uses local-only `user://prismgrid_save.json` storage.)*
- **Government Apps / Financial Features / Health:** No.
- **Content Rating (IARC):**
  - Violence / Sexual Content / Profanity / Gambling / User Interaction / Location Sharing: **No** to all.
  - Expected rating: **Everyone (E) / PEGI 3**.
- **Target Audience:** Ages 13+ *(or Everyone; avoid opting into "Designed for Families" initially unless you plan the extra family-policy review)*.
