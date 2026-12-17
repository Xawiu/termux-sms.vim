# termux-sms.vim

A native Vim plugin that turns your editor into a fully functional SMS client for Android. Built on top of the Termux API, it allows you to read, reply, and send SMS messages without ever leaving your terminal workflow.

## Features
* **Chronological Conversations:** Fetches SMS threads and generates readable Markdown files, neatly organized by the latest activity.
* **Address Book Integration:** Automatically resolves raw phone numbers into contact names using `termux-contact-list`.
* **Markdown Formatting:** Messages are styled beautifully with Markdown syntax, taking full advantage of your Vim color scheme.
* **Fern.vim Integration:** Seamlessly opens a side drawer via `fern.vim` to navigate through your contact list.
* **Built-in Composer:** Reply to threads or send new messages using a dedicated, split-window buffer. Just type your text and hit `:w` to send.

## Requirements
To use this plugin, you must be running Vim inside **Termux** on an Android device, with the following installed:
* [Termux:API](https://f-droid.org/en/packages/com.termux.api/) Android app
* `termux-api` package (`pkg install termux-api`)
* [fern.vim](https://github.com/lambdalisue/fern.vim) plugin

## Usage
* `:SMS` - Fetch the latest messages, generate the Markdown files, and open the Fern drawer to browse conversations.
* `:SMSReply` or `R` *(inside an SMS buffer)* - Open the composer to write a quick reply to the current contact.
* `:SMSSend [number]` - Open the composer to write a new message to a specific number.
