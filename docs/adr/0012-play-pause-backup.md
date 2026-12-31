# 0012: Hush carries out taps and take-off when the headphones' own link is dead

**Status:** accepted · 2026-12-27

## Context
"Pause when taken off" and touch controls run in the headphones, which send play and pause to the Mac over Bluetooth (AVRCP). On a WH-1000XM6 (firmware 3.1.5, macOS 27.2) that link sometimes dies until the next reconnect. The logs show when: the headphones subscribe to the Mac's play state about 8 s after connecting and finish setup at about 16 s. When playback started or stopped in between, they never answered again. This held for every connection recorded on 27 Dec 2026, happened with Hush closed, and was reproduced on purpose by starting a video 10.7 s after connecting.

Hush can't prevent it (the play state goes from macOS to the headphones directly) and can't reset that link alone. But taps (`A5 01`) and wearing changes (`F5 10 01`) still arrive on Hush's own channel.

## Decision
`PlayPauseBackup` compares the play state the headphones report with the Mac's. If they still disagree after 1.5 s, the link is dead, and Hush then plays or pauses the Mac on each tap and take-off. On a working link both agree and Hush does nothing. It waits 17 s after connecting, because the headphones deliver earlier taps themselves. Only a changed play state counts as a tap: the same message also announces that the microphone was switched on or off (last byte), and 0.1.2 took that for a tap and restarted paused videos during dictation. With two devices connected it acts only if the headphones name this Mac as the source.

macOS has no public way to read or set another app's play state, so this uses the private MediaRemote framework, which ADR 0009 had left out: `MRMediaRemoteSendCommand` to play or pause, and `MRNowPlayingRequest` through `/usr/bin/osascript`, because macOS answers that question only for Apple's own programs.

## Consequences
- The first tap or take-off on a dead link can take about 1.5 s; later ones are immediate.
- Hush must be running. The fault itself stays; reconnecting the headphones clears it.
- `osascript` runs about once a minute while connected (0.07 s of work).
- If a macOS update removes the private functions, the backup stops working and nothing else changes.
- Rejected: reconnecting automatically. It interrupts the sound and opens the same risky window again.
