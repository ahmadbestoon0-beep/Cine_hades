<p align="center">
  <img src="assets/brand/cinehades_logo.png"
       width="140"
       alt="Cinehades">
</p>
<h1 align="center">Cinehades</h1>
<p align="center">
  Everything you watch, in one app.<br>
  Movies, shows, anime, live TV, music, manga and audiobooks, with watch parties built in.
</p>
<p align="center">
  <a href="LICENSE"><img alt="Licence: GPL-3.0" src="https://img.shields.io/badge/licence-GPL--3.0-ffa53a"></a>
</p>
<p align="center"><img src="branding/screenshots/home.webp" alt="Cinehades home screen" width="100%"></p>

Cinehades

Cinehades is a media application for Windows, Android, macOS, Linux and iOS. It brings movies, television shows, anime, live TV, music, personal media servers and more together in one interface.

This repository contains the source code for Cinehades. It is intended for developers who want to inspect the code, build the application themselves or contribute improvements.

Contents

* What it does
    * Home, search and discovery
    * The player
    * Where things play from
    * Anime
    * Live TV
    * Music
    * Manga and audiobooks
    * Downloads
    * Your own servers
    * Party
    * Tracking
    * Updates
    * Using a remote or a controller
* Platforms
* What stays on your device
* Building from source
* The server side
* If you fork it
* How the code is laid out
* Making a release
* Finding problems
* Credits
* Disclaimer
* Licence

What it does

Home, search and discovery

The catalogue comes from TMDB. Home opens with a spotlight, then what’s popular and what you’re in the middle of. Discover is a wall of posters with filters. Every film and show has a details page with its cast, seasons and episodes, and every person has a page with what they’ve been in.

* Search finds movies, shows and people. You can also paste a stream link or a magnet into it and it plays.
* My List keeps what you want to watch. History keeps what you did watch and where you stopped.
* Continue watching picks a film or episode up at the second you left it.
* Sign in and your list, your progress, your settings, your manga and your audiobooks follow you from one device to the next.

<p align="center"><img src="branding/screenshots/discover.webp" alt="The Discover page" width="100%"></p>

The player

<p align="center"><img src="branding/screenshots/player.webp" alt="Cinehades player" width="100%"></p>

The player is built on mpv.

* Real HDR. 4K HDR is shown as HDR on an HDR screen and mapped to SDR on one that isn’t.
* Lossless surround, up to 7.1. TrueHD, DTS-HD and Atmos are passed straight through to a receiver or soundbar.
* Hardware decoding. 4K and 10-bit HEVC are decoded by the graphics card, not the processor.
* Upscaling. Anime4K, ArtCNN and NVScaler shaders sharpen lower-resolution video while it plays.
* Refresh-rate matching. The screen switches to the film’s frame rate so motion stays even.
* Subtitles. Full ASS rendering with libass, a style menu, a sync panel and support for external subtitle files.
* Skipping. Skip buttons for intros, recaps, previews and credits, wherever TheIntroDB has the timings.
* The rest. Chapters on the seek bar, every audio language in the file, an episode list inside the player, picture-in-picture, and a mini player that keeps the video going while you browse.

The video is a native mpv surface that sits behind the Flutter interface, not a texture copied into it.

Where things play from

* Built-in sources. Choose the order sources are asked in and switch off the ones you don’t want.
* Stremio addons. Paste an addon’s link and its streams show up next to everything else.
* Scraper plugins. JavaScript plugins from a repository you choose. Only add repositories you trust.
* P2P streaming. Torrents play while they download.
* Debrid. Real-Debrid, AllDebrid, Premiumize, Debrid-Link and TorBox.
* Links and magnets. Direct video links, HLS playlists and magnets.
* A local relay. Supports streams requiring particular headers or network access.
* Networks that block things. DNS-over-HTTPS support for resolving blocked hosts.

Anime

Anime has its own section, browsed from AniList with its filters, details pages and sources. If you connect AniList, your list there is kept up to date as you watch.

Live TV

<p align="center"><img src="branding/screenshots/live.webp" alt="Cinehades Live TV" width="100%"></p>

* Portals and playlists. Add IPTV portals and M3U playlists.
* Matches. Fixtures and scores from ESPN’s public scoreboard.
* Favourites are kept per portal.
* A portal browser for browsing categories.
* Sharing a channel. Watch live channels together in a room.

Music

Music is browsed from YouTube Music: search, home, artists, albums, playlists, charts, moods and radio. Your liked songs and playlists are kept with your account, lyrics show while a song plays, and the player keeps going while you use the rest of the app.

Manga and audiobooks

* Manga. A library and a reader that remembers your page and reading mode.
* Audiobooks. Search, listen, and pick up where you stopped.

Downloads

Save supported media for offline playback. Direct files resume after a pause, HLS streams are saved with their audio and subtitle tracks, and torrents are read in full.

Your own servers

Plex, Jellyfin and Emby get their own section. Sign in to a server and its libraries are browsable and playable in the same player.

Party

<p align="center"><img src="branding/screenshots/party.webp" alt="Cinehades Party" width="100%"></p>

Party is the social half of the app.

* Profiles. Custom names, avatars, bios, banners and status lines.
* Friends. Requests, friendships and blocking.
* Direct messages. Typing and read marks.
* Rooms with voice. Public and private rooms with voice controls.
* Watching together. Synchronised playback for everyone.
* Listening together. Shared music playback.
* Live TV together. Watch live channels with friends.
* Libraries on profiles. Display My List and music.
* A mini chat that floats over the rest of the app.

Tracking

AniList, Simkl and Trakt can be connected in Settings.

* Watching activity can be scrobbled automatically.
* Manga reading progress can sync with AniList.
* My List can sync with supported services.
* Imports preview changes before applying them.
* Offline updates wait in an outbox.

Updates

The application supports platform-specific update workflows, depending on the build configuration.

* Windows installer and portable updates.
* Android APK updates.
* Linux AppImage updates.
* macOS disk image updates.
* iOS download links.

Using a remote or a controller

The interface supports arrow keys, Enter and Escape, allowing navigation using keyboards, compatible TV remotes and game controllers.

Platforms

Platform	Minimum
Windows	10, x64
Android	7.1 (API 25)
macOS	14
Linux	Recent desktop distribution
iOS	15.5

What stays on your device

* Debrid keys are kept in the system keychain.
* Tracker sign-ins stay on the device.
* Personal media server sign-ins stay in the keychain.
* Media played from personal servers stays out of normal history and tracking.
* Pasted links, files and magnets are treated separately from normal catalogue activity.

Account data depends on the configured account server.

Building from source

What you need

* Flutter 3.47.1, exactly.
* Git.
* Python 3.
* Platform-specific build tools.

Get the code

git clone https://github.com/maresca672-cyber/Cine_hades.git
cd Cine_hades
flutter pub get

Configure the server settings:

cp lib/data/server_config.example.dart lib/data/server_config.dart

With empty example values, account-dependent features such as accounts and Party will not be available.

Keys

* TMDB. Configure a key using Settings or --dart-define=TMDB_API_KEY=yourkey.
* Trackers. Client IDs are configured in lib/data/trackers/tracker_keys.dart.

Windows

The player uses a patched Flutter engine:

flutter precache --windows
./windows/tool/install-patched-engine.ps1
flutter build windows --release

Android

flutter build apk --release --split-per-abi

Linux

Install the required libraries, fetch libmpv and build:

python3 scripts/fetch_linux_libmpv.py --dest libmpv-prefix
flutter build linux --release

macOS and iOS

Resolve Apple packages:

flutter build macos --config-only --release

For iOS:

flutter build ios --config-only --release --no-codesign

Then build:

flutter build ios --release --no-codesign

The platform workflow files contain the complete packaging instructions.

The server side

Three components can run on a server:

* Accounts and Party data: PocketBase.
* Voice: LiveKit.
* The live relay: a small program that shares live TV connections with a room.

Configure your own server addresses in lib/data/server_config.dart.

Features that do not depend on the account server can work without it.

If you fork it

You’re welcome to fork and modify the project.

1. Server configuration. Configure your own account server or leave account-dependent features disabled.
2. Update configuration. Configure your own update-list addresses and signing key.
3. Branding. Use your own name, logo and visual identity. Cinehades is the branding of this particular fork.

How the code is laid out

lib/
  main.dart
  core/
  data/
    server_config.example.dart
    app_settings.dart
    net.dart
    account/
    catalog/
    sources/
    playback/
    subtitles/
    anime/
    manga/
    music/
    audiobooks/
    live_tv/
    downloads/
    party/
    trackers/
    updates/
  dpad/
  media_servers/
  mpv/
  screens/
  widgets/
  services/
  models/
  utils/
packages/
  torrserver_flutter/
  screen_brightness_windows/
shared/
windows/
linux/
android/
ios/
macos/
scripts/
assets/
branding/

Making a release

1. Update the version in pubspec.yaml.
2. Build the required platforms.
3. Package the resulting files.
4. Upload the builds to your own distribution location.
5. Generate and sign the update manifest if automatic updates are configured.

Keep the private release-signing key secure.

Finding problems

When reporting a bug, include:

* Platform.
* Application version.
* What you were playing from.
* What happened and what you expected.

Credits

Cinehades builds on open-source projects and third-party services.

* Plezy (GPL-3.0), by edde746. The player, media-server engine and parts of TV remote navigation are adapted from Plezy.
* flutter-plezy, the patched Flutter engine for Windows.
* mpv, FFmpeg and libass, used for media playback.
* TorrServer (GPL-3.0), the torrent engine.
* PlayTorrio (GPL-3.0), for adapted anime sources and streaming integrations.
* nextlib (GPL-3.0), for Android video decoding.
* Metrolist and InnerTubeX, for adapted YouTube Music functionality.
* The Vyla SDK, for adapted film and television sources.
* Anime4K, ArtCNN and NVIDIA Image Scaling, for video upscaling shaders.
* TMDB, for the media catalogue. This product uses the TMDB API but is not endorsed or certified by TMDB.
* AniList, for anime catalogues and lists.
* TheIntroDB, for intro and segment timings.
* ESPN’s public scoreboard, for fixtures and scores.
* PocketBase and LiveKit, for account and voice functionality.
* Flutter, and the packages listed in pubspec.yaml.

Third-party components retain their original copyright notices and licences.

Disclaimer

Cinehades is a media player and browser. It does not host, store or distribute video, music, books or streams. Media availability depends on the sources, servers, addons, portals and playlists configured by the user. Users are responsible for ensuring that their use complies with applicable laws.

Licence

Cinehades is free software, released under the GNU General Public License, version 3. The full text is in LICENSE.

Copyright (C) 2026 Cinehades contributors.

This program is distributed in the hope that it will be useful, but without any warranty; without even the implied warranty of merchantability or fitness for a particular purpose. See the licence for details.

Third-party components retain their own copyright notices and licences.
