# Security

## Found a hole?

Please don't open a public issue for it. [Report it privately](../../security/advisories/new) instead, so it can be fixed before everyone knows. You only need a GitHub account.

Say what someone could do with it, and how to see it happen. An answer can take a few days, because this is a one-person side project. When it is fixed, the release notes will say so, with your name if you want it there.

Only the latest release gets fixes. To update, run the install command again.

## What matters most here

- Getting Old Habits to quit an app without the person closing it, or to lose their work.
- Getting it to move or replace files the person didn't cut.
- Using its permission to control Finder from another program.
- Getting the address bar to run something that wasn't typed, for example through the name of a folder.
- Getting `install.sh` to install anything that isn't signed with the Old Habits key.
- Getting at the signing key through the GitHub workflows.

An app that quits when it shouldn't, with nobody attacking anything, is a normal bug. [Report it here](../../issues/new?template=problem.yml).

## What it can do on your Mac

[What it can and cannot see](README.md#what-it-can-and-cannot-see) lists it. In short: no network code, no listening to the keyboard, no Accessibility permission, and Finder only if you allow it.
