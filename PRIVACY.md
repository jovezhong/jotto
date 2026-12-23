# jotto privacy policy

Last updated 19 December 2026.

jotto is a recorder for Apple Watch and iPhone, published by Hallidai Inc. This policy covers the jotto apps.

## The short version

jotto has no account, no server of ours, no analytics and no ads. We don't collect anything about you. Your recordings and transcripts stay on your devices unless you send them somewhere yourself.

## What jotto keeps, and where

- **Recordings.** Audio is recorded on your Apple Watch or iPhone. The watch passes it to your iPhone over Apple's own link between the two and deletes its copy once the iPhone has it. On the iPhone, audio from a transcribed recording is removed 30 days after it is transcribed; you can change that to 7 days, 1 year or forever in Settings. Record-only recordings keep their audio until you delete them.
- **Transcripts, titles, highlights and send templates.** These stay on your iPhone until you delete them.
- **Places,** if you turn on Location (see below). Each is kept with its recording on your iPhone and deleted with it.
- **Settings.** Kept on your iPhone.

All of it sits in jotto's own storage on the device. If you back up your iPhone, to iCloud or to a computer, jotto's data is part of that backup, under your Apple account and Apple's terms. Deleting a recording in jotto removes its audio and text from the iPhone. Deleting the app removes everything.

## Turning speech into text

By default, everything happens on your iPhone:

- Apple's on-device speech model transcribes the audio.
- Where Apple Intelligence is available, Apple's on-device language model writes the title and tidies the text. Where it isn't, jotto tidies by fixed rules.

Nothing is sent anywhere for this.

Set **Speech to text** to **Off** in Settings → Processing to skip transcription altogether (record only): recordings are kept as audio, with no transcript or title, and nothing is sent anywhere. If you later ask for a transcript of one, from its ⋯ menu, it is made the way Speech to text is then set, and on your iPhone while that is still Off.

**The optional Qwen3-ASR model.** If you choose to download it, your iPhone fetches the model files through the App Store, the way it fetches an app. If the App Store can't supply them, and in versions built from the source, they come from Hugging Face (huggingface.co) instead; as with any download, Hugging Face then sees your IP address. The model runs on your iPhone; no audio or text is sent to anyone.

**Your own API key, if you turn it on.** jotto does two jobs with a recording: speech to text, and tidying and titles. You can give either one, or both, to a cloud service you've signed up with, with your own key; one can go to a service while the other stays on your iPhone, and the two can go to different services. Which services jotto offers depends on the country of your App Store (see [Where you are](#where-you-are)). While a job is with a service:

- for speech to text, the audio of your recordings goes straight from your iPhone to the service you picked for it, to be transcribed;
- for tidying and titles, the text of your transcripts goes straight from your iPhone to the service you picked for it, to be titled and formatted;
- the service handles what it is sent under its own terms and privacy policy, which you agreed to when you got the key. Some services keep what they are sent for a time (ElevenLabs, for one, keeps audio and transcripts by default); their own policy says for how long, and how to change it;
- each key is kept in the iPhone's Keychain and is sent only to the service it is for.

We are not in the middle of this, and we never see your keys, your audio or your text. Until a key works, the job stays on your iPhone. Set a job back to Apple in Settings → Processing and it is done on your iPhone again.

## Where you are

jotto works the same everywhere, except for which cloud services "Your own API key" offers. jotto goes by the country of the App Store your iPhone uses.

- **In China mainland:** Alibaba Cloud Model Studio (阿里云百炼, from version 1.1), SiliconFlow (硅基流动), or another model service that operates in China mainland, at an address you enter. Only those services' own models are suggested.
- **Everywhere else:** OpenRouter; ElevenLabs, for speech to text only (from version 1.3); or another service that takes the same requests, at an address you enter.

Either way, jotto itself provides no AI service: transcription and writing happen on your iPhone unless you turn on your own key, and then only with the service you chose.

## Location

Location is off unless you turn it on, in Settings → Location → Note where you record (called Places in version 1.0). When it's on:

- jotto uses your iPhone's location at low accuracy. With location set to Always, it does so only while a recording goes on and until the recording is transcribed. With While Using, iOS lets jotto start only while it's open, so it uses location only when a recording is going on or being transcribed while you've opened jotto, stops once there is nothing left to transcribe, and iOS shows the location arrow meanwhile.
- jotto keeps the place where a recording began and each place it moved a few hundred metres to, as coordinates and a name, with the recording on your iPhone.
- To put a name to a place, jotto sends its coordinates to Apple's maps service, which answers with a name such as a park or a street. Apple handles them under its own privacy policy. Nothing else about your location leaves your iPhone.
- Turning Location off stops all of this. Places already kept stay with their recordings until you delete them.

## Calendar

Calendar is off unless you turn it on, in Settings → Calendar → Name recordings from your calendar (from version 1.3). When it's on:

- jotto asks for full access to your calendar. iOS has only two kinds of calendar access, adding events without seeing any, or full access, and reading an event's name needs the second.
- jotto reads the events around the time of a recording, on your iPhone, and keeps one thing: the name of the event the recording was made in, as the recording's title. All-day events and events you declined are skipped.
- jotto never adds, changes or deletes an event. Nothing else about your calendar is kept, and nothing from it leaves your iPhone except that name, as the title of a recording you send.
- Turning Calendar off stops all of this. Titles already given stay until you rename the recording.

## Sending things out

jotto sends a transcript or audio out of the app only when you ask it to: with Send, with Copy, or through a shortcut or automation you set up in Apple's Shortcuts app. Where it goes after that is up to the app or service you picked.

A recording's place goes with it only when Add the place is on as you send it. It's on unless you turn it off, and jotto remembers your choice for each template. The place is then a line in the text (and a line where it moved) and, with the audio attached, the location in the audio file.

## Permissions

- **Microphone**, to record. jotto records only after you start a recording, and the system shows its recording indicator the whole time.
- **Notifications**, to tell you when a transcript is ready. These are made on your iPhone; nothing is pushed from a server.
- **Location**, only if you turn it on in Settings → Location, as described above.
- **Calendar**, only if you turn it on in Settings → Calendar, as described above.

## What we receive

Nothing from the app. If you have agreed to share analytics with developers in your iPhone's settings, Apple may show us crash reports and usage figures for jotto with nothing in them that identifies you.

## Recording other people

You decide what to record. Laws about recording conversations differ from place to place; tell people before you record them, and follow the law where you are.

## Children

jotto isn't directed at children, and collects nothing from anyone.

## Changes

If this policy changes, the new version is published here with a new date. The history of this policy is public, in jotto's repository on GitHub.

## Contact

Questions about this policy: open an issue at <https://github.com/neethanwu/jotto/issues>.
