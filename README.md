# Laptop TV Box

**An old laptop becomes the TV box. Your phone is the remote.**

![A TV showing a "What do you want to watch?" screen, next to a phone showing the remote](docs/images/overview.png)

## Why I built it

My dad wanted to watch things on his TV that his Apple TV doesn't have. A computer can open almost any streaming service, but nobody wants to sit on the sofa with a keyboard and a mouse.

So I put an old laptop by the TV and made the phone the remote. The controls are inspired by a remote app for Apple TV.

Then I thought about everyone else at home, and about guests. That's why the TV shows a QR code. You scan it and the remote opens on your phone, with nothing to install. Several people can have a remote at the same time.

I also didn't want it open to the internet. The remote runs on the laptop itself and only answers on our home Wi-Fi.

The hardest part was making it work for people who don't care about computers. You pick something, and it plays. If something goes wrong, there's a Help button.

## How it works

![Your phone talks to an old laptop over the home Wi-Fi, and the laptop shows the picture on the TV through an HDMI cable](docs/images/how-it-works.png)

1. You tap a button on your phone.
2. The laptop gets the message over your home Wi-Fi and opens the service.
3. The picture and sound come out on the TV.

## The remote on your phone

![Three phone screens: choosing a service, controlling what is playing, and the help page](docs/images/phone-remote.png)

- **Watch:** big buttons for Netflix, YouTube, SVT Play and others. "Continue watching" opens the last service again.
- **Control:** pause, skip, volume, and a touchpad that moves an arrow on the TV, like on a laptop.
- **Help:** pick the problem in plain words, such as "No sound" or "The TV is black", and it tries to fix it for you.

## Connecting a phone

![The TV showing a QR code to scan. This one is an example.](docs/images/example-qr-screen.png)

There is no app to install. When nothing is playing, the TV shows a square code. Point the phone's camera at it, tap the link, and the remote opens.

*The code in this picture is only an example and doesn't lead anywhere. Each TV box makes its own, and it only works on that home's Wi-Fi.*

## It looks after itself

A TV box is only useful if nobody has to look after it, so much of the work went into the things you don't see:

- If the remote stops answering, it restarts by itself.
- If the browser freezes, it opens again where you were watching.
- If the sound ends up on the laptop, it moves back to the TV.
- After a restart, it goes back to being a TV box without anyone signing in.
- The volume buttons stop at 80%, so nobody gets a shock.

## Common questions

**Does it cost anything?** The project is free. You still need your own subscriptions for services like Netflix.

**Can a stranger control the TV?** The remote only answers on the home Wi-Fi. Anyone who is on that Wi-Fi can use it, much like picking up a remote from the sofa.

**Can I still use the TV's normal remote?** Yes, for turning the TV on and off and for the volume.

## For the technically curious

It runs on Windows and is written in PowerShell, a little C#, and plain HTML, CSS and JavaScript. The laptop runs a small web server, and the remote is a web page that it serves.

- [Setup guide and technical details](docs/SETUP.md)
- [The phone remote](src/remote.html)
- [The server on the laptop](src/server.ps1)

Released under the [MIT license](LICENSE).
