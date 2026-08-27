---
name: sermon-summary
description: Generate a concise summary of a dated Cornerstone Presbyterian Church sermon from its YouTube stream and save it to Jonah's Obsidian vault. Use when Jonah asks for a sermon summary for a specific date.
compatibility: Requires Ruby, yt-dlp, curl, mutool, network access, and access to ~/Documents/obsidian
---

# Sermon Summary

Create one accurate Obsidian note from the sermon within a full Cornerstone worship stream

## Input

Require a service date. If the year is omitted, use the most recent occurrence of that month and day that is not in the future. If the request can still refer to multiple services, ask for the year

Convert the date to `YYYY-MM-DD`

## 1. Fetch the video transcript

From this skill directory, run with a 300-second command timeout:

```bash
ruby scripts/fetch_sermon.rb YYYY-MM-DD
```

The script checks videos titled with the requested date and the previous date, then selects the video whose YouTube broadcast date matches the requested service date. This handles livestreams that Cornerstone creates or titles one day early

The script downloads and validates the English YouTube captions, downloads the bulletin PDF, extracts its text with `mutool`, and validates the bulletin date. It writes these files only after every step succeeds:

```text
/tmp/sermon-summary/YYYY-MM-DD/metadata.json
/tmp/sermon-summary/YYYY-MM-DD/transcript.txt
/tmp/sermon-summary/YYYY-MM-DD/bulletin.txt
```

A timeout or nonzero exit is a complete failure. Stop immediately. Do not read files from an earlier run and do not create a sermon note. Do not use local audio transcription, Swift, another PDF workaround, or Bible text as a substitute

## 2. Confirm metadata

Read `metadata.json` and `bulletin.txt`. Confirm the sermon title, preacher, series, and passage from the bulletin

Stop if any required metadata is unavailable or conflicts with the requested date or transcript. Do not copy bulletin discussion questions or add series context unless Jonah requests them

## 3. Bound the sermon

The transcript contains the full worship service. Select one continuous sermon region with this procedure:

1. Find the announced sermon passage
2. Find the preacher's transition or opening prayer immediately before the exposition
3. Use that point as the sermon start
4. Follow the exposition through its final application
5. Use the concluding prayer or clear transition to the Lord's Supper as the sermon end
6. Verify that the selected region contains sustained preaching between the Scripture reading and the next service element

Do not use a fixed time window or assume that the sermon is simply the middle of the stream. If either boundary remains uncertain, stop and explain what is uncertain

Read and summarize only the bounded sermon region

## 4. Write the note

Use the most recent file in `~/Documents/obsidian/Sermons/` as the formatting reference. Save the new note as:

```text
~/Documents/obsidian/Sermons/YYYY-MM-DD - Sermon Title.md
```

Use this structure:

```markdown
---
tags:
  - sermon
  - cornerstone
  - bible-book
date: YYYY-MM-DD
preacher: "Name"
series: "Series Name"
passage: "Scripture Reference"
video: "YouTube URL"
---

# Sermon Title

## Summary

Two or three sentences stating the sermon's central claim and how the preacher developed it

## Key Points

- Three to five concise points with brief explanations

## Key Scriptures

- **Reference** - how the preacher used it

## Application

1. One to three applications urged by the preacher
```

Target 400 to 700 words

## Accuracy rules

- Create the note only after the fetch script exits successfully and all three output files exist
- Use only claims supported by the sermon transcript
- Distinguish the preacher's message from the surrounding liturgy
- Include only Scripture passages used in the sermon
- Do not add outside theological explanation
- Do not invent quotations. Paraphrase when auto-generated captions are unclear
- Do not repeat frontmatter metadata in the note body
- Quote every frontmatter string value so values containing a colon remain valid YAML
- Do not add sections beyond the fixed structure unless Jonah requests them
- Match Jonah's vault style. Use no em dashes or semicolons, and omit the final period from each paragraph or list item
