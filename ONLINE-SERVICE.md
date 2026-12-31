# Text and summary by a program of your own

FUBS Meet writes text and summaries on your server. If you want another program to do it, choose **Settings** > **Captions and text** > **Online service** > **A program of your own** and enter its address and secret. This page says what that program must answer.

Services with the common interface (`/chat/completions`, `/audio/transcriptions`) need no program: choose **Common interface** and enter address, key and model names.

## Rules

- Every request carries `Authorization: Bearer <secret>`. Refuse all others with 401.
- The address begins with `https://`. Plain `http://` works only inside your own network.
- Answer each request at once; do the work afterwards. The server asks for the result.
- Answers are JSON. 429 and 5xx mean "try again"; the server tries four times. After any other error the server does the work itself.
- Redirects are not followed.

## Requests

`<address>` is what you entered, for example `https://ai.example.com/meet`.

| Request | Content | Your answer |
|---|---|---|
| `GET <address>/` | The test of the panel | `{"text": true, "summary": true}`: takes sound, writes summaries |
| `POST <address>/jobs` | The job (below) | `{"id": "123"}` |
| `PUT <address>/jobs/<id>/sound?person=1&start=4300&n=1&of=12` | One piece of sound: Ogg Opus, one person; `start` is its place in the meeting in milliseconds | `{}` |
| `POST <address>/jobs/<id>/start` | Everything has been sent | `{}` |
| `GET <address>/jobs/<id>` | Asked every few seconds, for up to six hours | The state (below) |

A piece sent twice has the same `n`: keep one.

### The job

```json
{
  "title": "Board meeting",
  "language": "fa",
  "want": ["text", "summary"],
  "people": [{ "id": 1, "name": "Ann" }, { "id": 2, "name": "Ben" }],
  "hints": "names and terms of the organization"
}
```

When only the summary is wanted, no sound follows. The job then carries the text:

```json
{ "text": { "people": [], "segments": [{ "i": 1, "p": 1, "t": 4300, "z": 6100, "x": "what was said" }] } }
```

`i` is the number of the sentence, `p` the person, `t` and `z` the start and end in milliseconds.

### The state

While you work: `{"state": "work", "part": 0.4}`. If it cannot be done: `{"state": "failed"}`. When finished:

```json
{
  "state": "done",
  "text": { "segments": [{ "p": 1, "t": 4300, "z": 6100, "x": "what was said" }] },
  "summary": {
    "overview": [{ "x": "The roof of the store was discussed.", "s": [1, 2] }],
    "subjects": [{ "x": "Roof", "s": [1] }],
    "decisions": [{ "x": "The roof is repaired before winter.", "s": [7] }],
    "tasks": [{ "x": "Ask two builders for prices", "who": "Ben", "by": "Saturday", "s": [9] }],
    "questions": [{ "x": "Who pays?", "s": [14] }]
  }
}
```

`s` names the sentences a point comes from, so that a click in the archive plays the place. Count the sentences from 1 in the order of their start. Every field of `summary` may be missing.

---
FUBS Meet 6.1.0
