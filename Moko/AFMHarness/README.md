# AFM harness

Runs Moko's real Apple Foundation Models code (the files in `Moko/Features/AFM`) against the
on-device model on a Mac, so prompt changes can be checked against real output instead of guessed.
Not part of the app target.

Needs macOS 27+ with Apple Intelligence turned on.

```sh
./run.sh                # every scripted debrief in Scenarios.swift
./run.sh weak strong    # only those scenarios
./run.sh cards custom   # custom quest cards (also: cards invent, cards insights)
```

Each debrief prints Moko's messages, how each reply was read (kind, scores, confidence) and the
final scores. `Session.swift` mirrors `DebriefSession`'s flow: opening, three follow-ups, and one
re-ask per question when a reply misses.

When you change a prompt, run the whole set and read every conversation. Things to watch for:
questions about feelings, re-asking what the user already said, made-up details, placeholder
text like `<person>`, and scores that don't separate the `weak` and `strong` scenarios.
