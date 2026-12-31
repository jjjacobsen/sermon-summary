---
name: sermon-summary
description: Generate a concise summary of a dated Cornerstone Presbyterian Church sermon from its YouTube stream and save it as a new note in Jonah's Obsidian vault. Use when Jonah asks for a sermon summary for a specific date.
compatibility: Requires Ruby, yt-dlp, curl, mutool, network access, and access to ~/Obsidian/Personal (or SERMON_SUMMARY_VAULT_DIR)
---

# Sermon Summary

Create one accurate Obsidian note from the sermon within a full Cornerstone worship stream

## Input

Require a service date. If the year is omitted, use the most recent occurrence of that month and day that is not in the future. If the request can still refer to multiple services, ask for the year

Convert the date to `YYYY-MM-DD`

Sermon notes live in `~/Obsidian/Personal/Sermons/` by default. Use `SERMON_SUMMARY_VAULT_DIR` when that environment variable is set, or a directory Jonah explicitly gives in the request, to override it

Never overwrite a note. Before fetching, list existing `YYYY-MM-DD - *.md` files in the target directory. If any exist for the service date, stop and report their paths. Never edit, replace, or move an existing sermon note

## 1. Fetch the video transcript

From this skill directory, run with a 300-second command timeout:

```bash
ruby scripts/fetch_sermon.rb YYYY-MM-DD
```

If `ruby` or `mutool` is installed through global mise but not on `PATH`, run:

```bash
mise exec -- ruby scripts/fetch_sermon.rb YYYY-MM-DD
```

The script checks videos titled with the requested date and the previous date, including ordinal dates such as `November 1st` and abbreviated month names. It selects a video whose `release_date` or local `release_timestamp` date (`TZ`, default `America/Chicago`) matches the requested service date. This handles streams titled on Saturday for a Sunday service, ordinal titles, and UTC/local date differences

The script downloads and validates the English YouTube captions, downloads the bulletin PDF named in the video description, extracts its text with `mutool`, and verifies that the bulletin date matches the requested service date. It writes these files only after every step succeeds:

```text
/tmp/sermon-summary/YYYY-MM-DD/metadata.json
/tmp/sermon-summary/YYYY-MM-DD/transcript.txt
/tmp/sermon-summary/YYYY-MM-DD/bulletin.txt
```

`transcript.txt` groups captions into 30-second blocks prefixed with `[HH:MM:SS]`. A timeout or nonzero exit is a complete failure. Stop immediately. Do not read files from an earlier run and do not create a sermon note. Do not use local audio transcription, Swift, another PDF workaround, or Bible text as a substitute

## 2. Confirm metadata and bulletin

Read `metadata.json` and `bulletin.txt`. Confirm the sermon title, preacher, series, and passage from the bulletin, and note the bulletin's order of service around the sermon (reports or announcements, Scripture reading, prayer of illumination or sermon, closing hymn, creed or confession, Lord's Supper, pastoral prayer)

Stop if any required metadata is unavailable or conflicts with the requested date or transcript. Do not copy bulletin discussion questions or add series context unless Jonah requests them

## 3. Bound the actual sermon

The transcript contains the full worship service, which can include long guest or ministry reports, announcements, singing, and Lord's Supper reflections that quote the sermon's passage. Bound the sermon manually:

1. Search `transcript.txt` for the bulletin passage, sermon title themes, preacher's transition to the text, and Scripture reading. Page through matches and surrounding blocks with `read` `offset`/`limit` or line ranges. Never rely on one un-paginated read because file tools can truncate around 50 KB before the sermon
2. Use the bulletin's order of service and announced preacher to separate the sermon from ministry reports, college or partner reports, announcements, and other speakers' talks. Exclude those reports even when they run many minutes or discuss Scripture
3. Set the sermon start at the preacher's transition into introducing the announced passage. A short sermon introduction before the public Scripture reading belongs to the sermon, but announcements or guest reports before that transition do not
4. Follow the exposition through every main point and the final application to the preacher's concluding sermon prayer or closing sentence
5. Set the sermon end at that concluding sermon prayer's `Amen` or the immediate call to stand and sing, before the next liturgical element (response hymn, creed or confession, Lord's Supper, or pastoral prayer). Do not include the Lord's Supper reflection or pastoral prayer, even when they repeat the sermon's passage or theme
6. Record the exact start and end `[HH:MM:SS]` markers and verify:
   - The block immediately before the start is non-sermon liturgy, music, or another speaker's report, and the block immediately after the end is non-sermon liturgy or music
   - The region contains sustained exposition of the announced passage and its applications by the announced preacher, with no unrelated guest talk inside
   - The region length is plausible for a sermon (typically about 25 to 60 minutes). Treat this only as a sanity check, never as a fixed time window

If either boundary or the preacher remains uncertain, stop and explain what is uncertain. Read the entire bounded sermon region across all needed pages and summarize only that region

## 4. Write a new note

Use the most recent note in the target sermon directory as the formatting reference. The current reference style has quoted frontmatter strings, a quoted tag list, no metadata block under the title, hyphen `-` separators, and blank lines between list items. Save the new note as:

```text
<sermon directory>/YYYY-MM-DD - Sermon Title.md
```

Replace `/` with `-` in the title when building the filename. Check again that neither the target path nor any other `YYYY-MM-DD - *.md` note exists. Never overwrite an existing file: create a new file only. If using the shell to write, use noclobber (`set -o noclobber`) so an existing file cannot be replaced

Use this structure:

```markdown
---
tags:
  - "sermon"
  - "cornerstone"
  - "bible-book"
date: "YYYY-MM-DD"
preacher: "Name"
series: "Series Name"
passage: "Scripture Reference"
video: "YouTube URL"
---

# Sermon Title

## Summary

Two or three sentences stating the sermon's central claim and how the preacher developed it

## Key Points

- **Point label** - Explanation of the point and how the preacher supported it

- **Point label** - Explanation of the next point

## Key Scriptures

- **Reference** - How the preacher used it

## Application

1. One to three applications urged by the preacher
```

Target 400 to 700 words in the note body

## Accuracy rules

- Create the note only after the fetch script exits successfully, all three output files exist, and the target note does not already exist
- Never overwrite, rename, or edit an existing note in the sermon directory
- Use only claims supported by the bounded sermon transcript
- Distinguish the preacher's sermon from announcements, ministry reports, and surrounding liturgy
- Include only Scripture passages used in the sermon
- Do not add outside theological explanation
- Do not invent quotations. Paraphrase when auto-generated captions are unclear
- Do not repeat frontmatter metadata in the note body
- Quote every frontmatter string value so values containing a colon remain valid YAML
- Do not add sections beyond the fixed structure unless Jonah requests them
- Match the most recent vault note's style. Use no em dashes or semicolons, and omit the final period from each paragraph or list item
