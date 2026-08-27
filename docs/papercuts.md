# Papercuts

## 2026-08-27

- `pdftotext` was unavailable while extracting sermon metadata from the bulletin PDF. The agent improvised with Swift even though `mutool` was already installed. The fetch script now requires `mutool` and exits if PDF extraction fails
- YouTube's caption endpoint returned HTTP 502 after about 40 seconds on each of the first two attempts. The third request succeeded. The fetch script now downloads the caption URL directly with bounded `curl` retries and writes final output files only after captions and bulletin text both pass validation
