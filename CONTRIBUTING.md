# Contributing

Thanks for wanting to help. This is a one-person side project, so an answer can take a few days.

## Something is wrong

[Open an issue](../../issues/new/choose). The form asks for what is needed to find it. An app that quit when it shouldn't have matters most, so please report those even if it only happened once.

If it's a security hole, don't open an issue. [SECURITY.md](SECURITY.md) says how to report it privately.

## You miss a Windows habit

[Say which one](../../issues/new?template=habit.yml). It takes two answers and no code, and it decides what gets built next.

## You want to change something

- **A bug fix:** send a pull request.
- **Anything bigger, above all a new habit:** open an issue first, so you don't build something that ends up not going in.

A new habit fits if people bring it from Windows, it can be switched off, and it needs no new permission. [Add a habit](README.md#add-a-habit) shows where it goes.

These won't go in, because the README promises people they aren't there:

- network code
- anything that listens to the keyboard
- anything that asks for the Accessibility permission

Only send code you wrote yourself. If part of it comes from somewhere else, say so and link it. Code from GPL projects, such as Swift Quit, can't go in at all. Old Habits is MIT, and so is whatever you send.

## Before you send it

1. Keep it to one thing.
2. Put decisions in `HabitsCore`, with a test. When it isn't clear whether an app should quit, it should stay open.
3. Run `swift test`. If you touched windows or clicks, run `scripts/live-check.sh` too.
4. Try it on your own Mac, and say which macOS version you used.
5. Leave `CHANGELOG.md` and `VERSION` alone. They change at release.

Using AI to write it is fine. You still have to understand it and have tried it.
