# Install Murmur on your iPhone from a Windows PC (free)

You need: your iPhone, a Windows PC, a USB cable, and your normal Apple ID. No developer account.
It takes about 15 minutes the first time. After that, updating takes about a minute.

## One-time setup on the PC
1. Install **iTunes** and **iCloud** from apple.com: the versions from Apple's own website,
   not the Microsoft Store. Sideloadly needs their drivers.
   - iTunes: https://www.apple.com/itunes/download/win64
   - iCloud: https://support.apple.com/en-us/HT204283
2. Download and install **Sideloadly** from https://sideloadly.io.

## One-time setup on the iPhone
3. Plug the iPhone into the PC. On the iPhone, tap **Trust**, then enter your passcode.
4. Turn on Developer Mode: **Settings → Privacy & Security → Developer Mode → On**.
   The iPhone restarts. After it restarts, tap **Turn On** and enter your passcode.
   (If Developer Mode isn't listed, do steps 5–7 once and it appears.)

## Install (repeat this to update)
5. On the PC, download **Murmur.ipa** from
   https://github.com/brandonngandu/murmur/releases/tag/ios-latest
6. Open Sideloadly and drag `Murmur.ipa` onto it. Check that your iPhone is selected at the top.
   Type your Apple ID email in the **Apple account** box and click **Start**.
   Enter your Apple ID password, and the 2-factor code if asked.
   (Sideloadly sends these only to Apple, to sign the app.)
7. When it says **Done**, go to the iPhone and open
   **Settings → General → VPN & Device Management**. Tap your Apple ID under
   "Developer App" and tap **Trust**.
8. Open **Murmur** from your home screen. 🎉

## Skip the cable next time (optional)
Pair once over a cable, then everything works over Wi-Fi:
open **iTunes** with the iPhone plugged in, click the small phone icon, tick
**Sync with this iPhone over Wi-Fi**, click **Apply**, and unplug. When the PC and iPhone are
on the same Wi-Fi, Sideloadly lists the iPhone with a Wi-Fi symbol.

## Good to know
- **The app stops opening after 7 days** (Apple's rule for free accounts). Your notes are kept.
  To renew, plug in and click Start in Sideloadly again (steps 5–6).
  Or, in Sideloadly's **Advanced options**, turn on **Automatic refresh**. Then it renews
  over Wi-Fi whenever the PC is on and the iPhone is on the same network.
- **Updating** works the same way: download the newest Murmur.ipa and repeat steps 5–6.
  Your notes stay.
- If Sideloadly reports an error, the most common fixes are to reinstall iTunes from
  apple.com (step 1), unplug and replug the iPhone, or wait a minute and try again
  (Apple limits how often a free account can sign apps).
