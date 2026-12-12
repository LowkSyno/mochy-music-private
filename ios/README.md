# Re:Play for iPhone (early)

> Built on top of **Mochy Music** by realidkroo: https://github.com/realidkroo/mochy-music
> Mochy grew out of ViviMusic and Metrolist. Please support the real dev!

This is the iPhone version of Re:Play: a SwiftUI app with the same look and the same friends system as the
Android app, so iPhone and Android friends see each other, react to each other and play along.

## What's in version 0.1

- Search YouTube Music (songs), with suggestions while you type and your recent searches
- Home: friends who are playing right now, "Jump back in", YouTube Music's own shelves, albums and playlists
- Player: blurred moving cover background, swipe the cover to skip, synced lyrics (LRCLIB), queue you can
  reorder, sleep timer, AirPlay, share
- Radio: after the song you pick, similar songs keep coming
- Background playback, lock screen and Control Center controls, AirPods buttons, the Dynamic Island shows the song
- Liked songs, recently played, minutes listened this week
- Friends: your friend card (tap it for your QR code), add by code / username / link / camera, requests,
  statuses (online, idle, do not disturb, appear offline), what friends are playing, play along,
  emoji reactions, the weekly leaderboard, profile pictures
- Shake to report a bug (goes to the same bug_reports table as Android)

## New since 0.1

- The song's cover fills the whole Lock Screen, as sharp as YouTube has it and cut square (no black bars)
- Live lyrics on the Lock Screen and in the Dynamic Island: the line being sung, the next one, a moving
  progress bar and play / pause / skip, in the cover's colours (Settings → Lock Screen turns it off)
- Your own playlists: make one from any song's menu, the queue or a whole list; rename, reorder, delete
- Spotlight: your liked songs and playlists show up when you swipe down on the Home Screen and search
- Siri and Shortcuts: "Play Gym in Re:Play", "Play a song in Re:Play", "Shuffle my likes in Re:Play"
- iOS 18: Re:Play buttons for Control Center and the Action Button (play/pause, next song, shuffle likes)
- Downloads: save a song, a playlist or all your likes to the phone and play them with no internet
  (Library → Downloads; Settings → "Download songs I like" saves every ♡ by itself). Free, like everything here

- The DJ (Home → Your DJ, or "Start my DJ in Re:Play"): a set from your own listening in short runs (on repeat,
  fresh finds, what friends are playing, throwbacks, deep likes, all-timers) with a voice between them; the music
  dips while it talks, its words show as captions and on the Lock Screen card. Pick its voice in Settings → DJ

- Listen together (Friends tab): start a room, share its code or link, and everyone who joins hears the same
  song at the same moment; friends hosting a room get a Join button. Same rooms as the Android app

- Blend (Friends tab, or a friend's card): one mix from what you and your friends play most, with your taste
  match and the artists you share. New every day and the very same mix on everyone's phone, iPhone or Android;
  save it and the playlist mixes itself again each day

- Podcasts (Library → Podcasts): search any show on YouTube Music, follow it and see new episodes; every episode
  remembers where you stopped (and Home shows the ones you're in the middle of). Skip back 15 / ahead 30 seconds
  from the app, the Lock Screen or your headphones, and play at 0.8× to 2× without the voices going squeaky
- Widgets: "Quick play" on the Home Screen (shuffle likes, your DJ, continue your podcast, play / pause) and a
  "Re:Play button" for the Lock Screen or Home Screen that does the one thing you pick (touch and hold → Edit).
  They start the music without opening the app. iOS 18 also gets DJ and podcast buttons for Control Center, and
  Siri knows "Continue my podcast in Re:Play"
- Lyrics cards: hold a lyric line (or Share → Lyrics card), pick up to 6 lines and send them as a picture in the
  cover's colours: a card for chats or a full-size story for Instagram
- Artists and albums: search shows the artist and their albums above the songs; an artist's page has their top
  songs, albums, singles, videos, "fans also like" and Play / Shuffle / Radio. Tap the artist's name in the player
  to open it, or pick "Go to artist" in any song's ••• menu. Siri: "Play an artist in Re:Play"
- New-episode alerts for the podcasts you follow (iOS checks every few hours in the background; turn them off in
  the iPhone's Settings → Notifications → Re:Play)
- Spatial audio: with AirPods, Control Center → Spatialize Stereo works in Re:Play, head tracking included
- Follow artists from their page; they wait for you in Library → Artists
- Browse (Search with nothing typed): Charts, New releases and every mood and genre as a tile, each opening its
  playlists and albums; Charts also ranks the top artists
- Song wallpapers (player → Share → Make wallpaper): four looks (Glow, Poster, Cover, Minimal) shown under a
  lock screen clock, saved to Photos. In Shortcuts, "Get song wallpaper" + "Set Wallpaper" swaps it for you
- Touch and hold the app icon: Shuffle likes, My DJ, Continue podcast, Search
- Your listening (Library → This week): minutes for the last 6 weeks, what's on repeat, top artists, most played,
  and a "My week on Re:Play" story card to share
- Sleep timer "when this song ends" (or "when this episode ends"); the next one waits, ready, for the morning

## Installing with AltStore (Windows PC)

1. On the PC: install iTunes and iCloud **from Apple's website** (not the Microsoft Store), then install
   AltServer from https://altstore.io and start it (it sits in the tray).
2. Plug the iPhone in with a cable, tap "Trust" on the phone. In the tray: AltServer → Install AltStore →
   pick the iPhone → sign in with your Apple ID.
3. On the iPhone: Settings → General → VPN & Device Management → trust your Apple ID.
   On iOS 16 and newer also turn on Settings → Privacy & Security → Developer Mode (the phone restarts).
4. Get `RePlay.ipa` onto the phone (AirDrop, Files, iCloud Drive), open AltStore → My Apps → "+" → pick it.
5. Free Apple IDs: the app has to be refreshed every 7 days. Keep AltServer running on the PC on the same
   Wi-Fi and AltStore refreshes it by itself, or tap "Refresh All".

## For testers

- Friends need a username first (Friends tab). Add the Android people with their RP- code.
- Something broke? Shake the phone, write what happened, keep "Include app info" on, send.
- Songs that won't play: say which song in the report; YouTube changes things often.

## Building

GitHub builds it on every push that touches `ios/` (workflow: `.github/workflows/ios.yml`) and attaches
`RePlay.ipa` to the run. On a Mac you can also run `brew install xcodegen && cd ios && xcodegen generate`
and open `RePlay.xcodeproj`.

The friends server address and its public key come from the repository secrets `SUPABASE_URL` and
`SUPABASE_ANON_KEY`. Without them the app still plays music; friends just stay off.
