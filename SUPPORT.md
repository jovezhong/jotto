# jotto help

jotto records on your Apple Watch or iPhone and turns the recording into text on your iPhone.

## Get in touch

Found a bug, stuck on something, or have an idea: [open an issue](https://github.com/neethanwu/jotto/issues/new). Say what you did, what you expected and what happened, and which iPhone and Apple Watch you use. Please leave out anything private from your recordings.

Questions about privacy are answered in the [privacy policy](https://neethanwu.com/jotto/privacy).

## Common questions

**I stopped recording. Where is the text?**
The watch records in parts of about a minute and sends each to your iPhone. They're heard as soon as jotto is running there; iOS doesn't keep it running by itself, so otherwise they wait until the watch wakes jotto, which it does when you look at the recording and when you stop. A short recording is often ready a few seconds after you stop, with a notification. A longer one gets a notification saying it's saved: open jotto and it's transcribed, and it keeps going if you then lock your iPhone. With Location on (below), jotto keeps running while you record, so each part turns into text as it arrives and the recording is ready moments after you stop. If the iPhone was out of reach, the parts go over once it's back.

**The first recording is taking a long time.**
The first time, your iPhone downloads Apple's speech model for your language, and the recording says it's getting the speech model ready. Keep jotto open on Wi-Fi until it finishes. If it says it couldn't get the model, tap Try again with jotto open.

**How do I stop a recording?**
Hold the orange dot for a second. A tap alone doesn't stop it, so a brush of the sleeve can't end a recording.

**Can I start recording without opening jotto?**
On Apple Watch Ultra, set the Action Button to jotto: on the watch, open Settings → Action Button → Action, choose jotto, then Record or Mark. A press then starts a recording, and a press while recording marks a moment. On Series 9 and later (and Ultra 2 and later), double tap does the same while jotto is on screen. On any watch, you can add jotto to your watch face or Smart Stack, or say "Record with jotto". Settings → Start recording on your iPhone shows the ways your watch has.

**Can I cut the start or end off a recording?**
Open the recording, tap ⋯ → Trim, and drag the two edges in. The first and last thing kept show underneath, with the line cut off next to each. Done asks whether to trim that recording for good, or keep it whole and save the part in between as a new recording. The transcript, highlights and places move with the cut. Trimming needs the recording's audio, so do it while jotto still keeps it (Settings → Keep audio); after that only the text is trimmed.

**Can I record without a transcript?**
Yes. In Settings → Processing → Speech to text, choose Record only. Recordings are saved as raw audio, with a time-based title, and no transcription or API calls are made. Open one to play it or send the audio file.

**My recordings have a time for a name instead of a title.**
Titles and the tidier formatting are written by Apple Intelligence on your iPhone. Where it isn't available or is turned off, jotto names a recording by its time and cleans the text up by rule. You can rename any recording by tapping its title.

**It gets words wrong when I mix languages.**
Apple's speech model works best when a recording stays in one language. In Settings → Processing → Speech to text you can download Qwen3-ASR, which hears many languages, even switching within one recording, or use your own API key.

**What does "Your own API key" do?**
It has a cloud service you've signed up with do the transcribing and formatting instead of your iPhone. Your recordings then go straight from your iPhone to that service and you pay it directly. Turn it off in Settings → Processing and everything happens on your iPhone again. Which services are offered depends on where you are (below).

**Which services can I use with my own key?**
It depends on the country of the App Store your iPhone uses:

- In China mainland: Alibaba Cloud Model Studio (阿里云百炼, from version 1.1) or SiliconFlow (硅基流动), each with one key for transcription and formatting, or another model service that operates in China mainland, at an address you enter (for example DeepSeek for formatting).
- Everywhere else: OpenRouter, with one key for both, or another service that takes the same requests, at an address you enter.

Everything else in jotto works the same in every country.

**What does Location do?**
Settings → Location → Note where you record (called Places in version 1.0) keeps the place each recording was made, and each place it moved a few hundred metres to, and shows them on the recording. Following your location also keeps jotto running while your watch records, which is what lets the text arrive as you go. Choose Always when iOS asks: jotto then uses location only while a recording goes on and until it's transcribed. With While Using, iOS only lets jotto start following while it's open, so it keeps going from the last time you opened jotto and iOS shows the location arrow. Places stay on your iPhone; when you send a recording, Add the place decides whether its place goes with it.

**How long is my audio kept?**
30 days after a recording is transcribed, unless you change it in Settings → Keep audio. Transcripts stay until you delete them. Record-only recordings keep their audio until you delete them.

**How do I delete a recording, or everything?**
Swipe a recording to the left and tap Delete; its audio and text are removed from the iPhone. Deleting the app removes everything.
