# Murmur: voice notes to yourself, plus a place for everything you want to keep

Murmur is a web app you install on your iPhone from Safari. It runs full-screen
from your home screen like a normal app. You don't need a Mac, Xcode, the App
Store or a developer account.

## What it does
**Voice notes, the core.** Tap the ember button and talk. You get a live waveform, and your words appear as you speak where iOS allows it. You can pause, resume, discard, or mark a note important. Each note keeps the audio, the transcript and a waveform card.

**A visual "second brain", modeled on mymind:**
- **Save anything.** Voice notes, rich notes (bold, italic, headings, bullet lists, tick-off checklists), links, quotes and images. Paste copied text, links or screenshots with the Paste button, or paste anywhere in the app.
- **No folders, just a wall.** A masonry grid where each card is shaped by what it is: photos edge to edge, notes on paper, quotes in large serif type, links with their preview image (videos get a play badge, products a price tag), and voice notes as waveforms.
- **Things are organized for you.** Every card is tagged automatically. Link previews (title, image, site) are filled in. Images get colour detection, so `color:blue` finds blue pictures.
- **Optional AI with your own Claude API key** (Settings). Every save gets a clean title, a **TL;DR**, smart tags and a type (article, video, product, recipe, book, place…). Images also get their text read out and the scene described, so search finds a screenshot by the words in it. AI tags are shown in ember, your own tags in grey, and you can remove or add any.
- **Search your mind.** One big search field. Tap it for quick filters by type, colour, tag and date. It searches titles, transcripts, notes, summaries, text in images and page descriptions. You can also type operators: `#tag`, `type:video`, `color:red`, `site:youtube`, `is:important`, `is:todo`, `today`, `week`, `month`.
- **Spaces.** Smart collections: give one a search (e.g. `#recipe` or `type:image color:green`) and matching cards join automatically. You can also add any card by hand from its detail view, and there are one-tap starters (To-do, Reading list, Watch later, Wishlist…).
- **Serendipity.** One forgotten card at a time. Swipe right (or ✓) to keep it, left (or ✕) to let it go.
- **Card details.** Edit the title and body, read the TL;DR, add a private "mind note", edit tags, see colour swatches (tap one to find similar), pick spaces, mark important or done, share, delete (with undo).
- **Private.** Everything stays on your phone and works offline. Export and import backups. Light and dark mode follow your phone.

## Put it on your iPhone (free, about 5 minutes, no Mac)
The app has to be served over HTTPS. GitHub Pages does that for free:

1. In Safari, go to github.com and sign up or sign in.
2. Tap **+ → New repository**. Name it `murmur`, set it to **Public**, and tick
   **Add a README**. Create it.
3. In the repository, tap **Add file → Upload files**. Choose every file from this
   folder: `index.html`, `app.js`, `styles.css`, `sw.js`, `manifest.webmanifest`,
   `icon-180.png`, `icon-512.png` and `ai.js`. To get them on your phone, unzip
   `murmur.zip` in the Files app first. Commit.
4. Go to **Settings → Pages**. Under "Branch", choose `main` and `/ (root)`, then Save.
   After about a minute your app is live at `https://YOUR-USERNAME.github.io/murmur/`.
5. Open that link **in Safari**. Tap **Share → Add to Home Screen → Add**.
6. Open Murmur from your home screen. Tap the red button and allow the microphone.

(Netlify Drop at app.netlify.com/drop also works: drag the folder onto the page from
any computer.)

## Good to know
- **Your notes stay on your phone.** They are stored only in the home-screen app,
  and Safari keeps a separate copy if you also use it there. Nothing is uploaded.
  Use **Menu → Export backup** now and then. It opens the share sheet, so you can
  save the file to Files or iCloud Drive.
- **Live transcription** uses Apple's built-in speech recognition. Some iOS versions
  limit it in home-screen apps. If no words appear while you talk, the audio is still
  saved: open the note and tap the 🎤 on the iOS keyboard to dictate the transcript.
- If you switch apps or lock the phone while recording, the note is saved
  automatically, because iOS cuts off the microphone in the background.
- **AI costs.** The AI uses Claude Opus 5.5 on your own Anthropic account, at a low effort setting to keep each save cheap. The key is kept only on your phone and is never put in backups. Anyone holding your unlocked phone could read it, so use a key with a spending limit.
- **Link previews** come from microlink.io (free, about 50 a day). You can turn them off in Settings.
- **Reminders and alerts** aren't included. iOS only lets web apps show
  notifications through a push server.
- **To update the app,** re-upload the changed files to GitHub. The app picks them
  up the next time it opens with a connection.
