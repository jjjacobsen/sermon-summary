#!/usr/bin/env ruby

require "cgi"
require "date"
require "fileutils"
require "json"
require "open3"

ENV["TZ"] ||= "America/Chicago"

CHANNEL_URL = "https://www.youtube.com/@cornerstonepresfranklin/streams"
MONTH_NUMBERS = (1..12).each_with_object({}) do |month, numbers|
  numbers[Date::MONTHNAMES[month].downcase] = month
  numbers[Date::ABBR_MONTHNAMES[month].downcase] = month
end
MONTH_PATTERN = MONTH_NUMBERS.keys.map { |name| Regexp.escape(name) }.sort_by(&:length).reverse.join("|")
DATE_PATTERN = /\b(#{MONTH_PATTERN})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b/i
YTDLP_NETWORK_ARGS = ["--socket-timeout", "15", "--retries", "3"]
CURL_NETWORK_ARGS = [
  "--fail",
  "--location",
  "--show-error",
  "--connect-timeout", "15",
  "--max-time", "90",
  "--retry", "2",
  "--retry-all-errors",
  "--retry-max-time", "240"
]

def run!(*command)
  stdout, stderr, status = Open3.capture3(*command)
  return stdout if status.success?

  warn stderr
  abort "Command failed: #{command.first}"
end

def run_visible!(*command)
  return if system(*command)

  abort "Command failed: #{command.first}"
end

def date_from_title(title)
  match = title.match(DATE_PATTERN)
  return unless match

  Date.new(match[3].to_i, MONTH_NUMBERS.fetch(match[1].downcase), match[2].to_i)
rescue Date::Error
  nil
end

def broadcast_dates(info)
  dates = []
  dates << Time.at(info["release_timestamp"]).getlocal.to_date if info["release_timestamp"]
  dates << Date.strptime(info["release_date"], "%Y%m%d") if info["release_date"]
  dates
end

def caption_url(info)
  captions = info.dig("automatic_captions", "en")
  abort "YouTube did not provide English captions" unless captions

  captions.find { |caption| caption["ext"] == "vtt" }&.fetch("url") ||
    abort("YouTube did not provide VTT captions")
end

def bulletin_url(info)
  description = info["description"].to_s
  description[/Bulletin:\s*(https?:\/\/[^\s<>]+\.pdf(?:\?[^\s<>]*)?)/i, 1] ||
    description[%r{(https?://[^\s<>]+\.pdf(?:\?[^\s<>]*)?)}, 1] ||
    abort("The video description does not contain a bulletin PDF")
end

def bulletin_has_date?(text, date)
  heading = text[0, 5_000].gsub(/\s+/, " ")
  months = [Date::MONTHNAMES[date.month], Date::ABBR_MONTHNAMES[date.month]].uniq
  months.any? do |month|
    month_pattern = Regexp.escape(month)
    heading.match?(/\b#{month_pattern}\.?\s+0?#{date.day}(?:st|nd|rd|th)?\s*,?\s+#{date.year}\b/i) ||
      heading.match?(/\b0?#{date.day}(?:st|nd|rd|th)?\s+#{month_pattern}\.?\s*,?\s+#{date.year}\b/i)
  end
end

def timestamp_seconds(timestamp)
  hours, minutes, seconds = timestamp.split(":").map(&:to_f)
  (hours * 3_600) + (minutes * 60) + seconds
end

def format_timestamp(seconds)
  format("%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
end

def parse_vtt(path)
  emitted = []
  segments = []
  segment_start = nil
  segment_words = []

  File.read(path).split(/\r?\n\r?\n/).each do |block|
    block_lines = block.lines.map(&:strip)
    timestamp = block_lines.find { |line| line.include?(" --> ") }
    next unless timestamp

    start_time = timestamp.split.first
    body_start = block_lines.index(timestamp) + 1
    text = block_lines[body_start..].join(" ")
    text = CGI.unescapeHTML(text.gsub(/<[^>]+>/, ""))
    text = text.gsub(/\s+/, " ").sub(/\A(?:>>\s*)+/, "").strip
    next if text.empty?

    words = text.split
    overlap = [emitted.length, words.length].min
    overlap -= 1 while overlap.positive? && emitted.last(overlap) != words.first(overlap)

    new_words = words.drop(overlap)
    next if new_words.empty?

    emitted.concat(new_words)
    cue_seconds = timestamp_seconds(start_time).floor
    if segment_start && cue_seconds - segment_start >= 30
      segments << [segment_start, segment_words]
      segment_start = nil
      segment_words = []
    end
    segment_start ||= cue_seconds
    segment_words.concat(new_words)
  end

  segments << [segment_start, segment_words] if segment_start
  segments.map do |start_seconds, words|
    "[#{format_timestamp(start_seconds)}] #{words.join(" ")}"
  end
end

def main
  $stdout.sync = true

  unless ARGV.length == 1
    abort "Usage: ruby scripts/fetch_sermon.rb YYYY-MM-DD"
  end

  requested_date = Date.iso8601(ARGV.first)
  output_dir = File.join("/tmp/sermon-summary", requested_date.iso8601)
  FileUtils.rm_rf(output_dir)
  FileUtils.mkdir_p(output_dir)

  puts "Finding Cornerstone streams..."
  playlist = JSON.parse(run!(
    "yt-dlp",
    *YTDLP_NETWORK_ARGS,
    "--flat-playlist",
    "--dump-single-json",
    CHANNEL_URL
  ))

  candidate_title_dates = [requested_date, requested_date - 1]
  candidates = playlist.fetch("entries").select do |entry|
    candidate_title_dates.include?(date_from_title(entry.fetch("title")))
  end

  puts "Checking #{candidates.length} dated stream candidate#{"s" unless candidates.length == 1}..."
  resolved = candidates.map do |entry|
    info = JSON.parse(run!(
      "yt-dlp",
      *YTDLP_NETWORK_ARGS,
      "--skip-download",
      "--dump-single-json",
      entry.fetch("url")
    ))
    [entry, info]
  end

  matches = resolved.select do |_entry, info|
    broadcast_dates(info).include?(requested_date)
  end

  if matches.empty?
    abort "No stream was broadcast on #{requested_date.iso8601} (checked #{candidates.length} dated candidates)"
  end
  if matches.length > 1
    choices = matches.map { |entry, info| "#{entry.fetch("title")} (#{info.fetch("webpage_url")})" }.join("\n")
    abort "Multiple streams match #{requested_date.iso8601}:\n#{choices}"
  end

  _entry, info = matches.first
  video_url = info.fetch("webpage_url")
  puts "Selected broadcast on #{requested_date.iso8601}: #{info.fetch("title")}"

  source_vtt_path = File.join(output_dir, "source.en.vtt")
  puts "Downloading YouTube captions for #{video_url}..."
  run_visible!(
    "curl",
    *CURL_NETWORK_ARGS,
    "--output", source_vtt_path,
    caption_url(info)
  )

  transcript = parse_vtt(source_vtt_path)
  abort "YouTube returned an empty transcript" if transcript.empty?

  last_timestamp = transcript.last.match(/\A\[(\d{2}:\d{2}:\d{2})\]/)[1]
  if timestamp_seconds(last_timestamp) < info.fetch("duration") * 0.75
    abort "YouTube returned an incomplete transcript"
  end

  source_pdf_path = File.join(output_dir, "source.bulletin.pdf")
  source_bulletin_path = File.join(output_dir, "source.bulletin.txt")
  pdf_url = bulletin_url(info)

  puts "Downloading the bulletin PDF..."
  run_visible!(
    "curl",
    *CURL_NETWORK_ARGS,
    "--output", source_pdf_path,
    pdf_url
  )

  puts "Extracting bulletin text with mutool..."
  run_visible!(
    "mutool",
    "draw",
    "-F", "txt",
    "-o", source_bulletin_path,
    source_pdf_path
  )

  bulletin = File.read(source_bulletin_path)
  abort "The bulletin PDF produced no text" if bulletin.strip.empty?
  abort "The bulletin date does not match #{requested_date.iso8601}" unless bulletin_has_date?(bulletin, requested_date)

  metadata = {
    "date" => requested_date.iso8601,
    "id" => info.fetch("id"),
    "title" => info.fetch("title"),
    "channel" => info["channel"],
    "duration_seconds" => info["duration"],
    "video_url" => video_url,
    "bulletin_url" => pdf_url
  }

  File.write(File.join(output_dir, "transcript.txt"), transcript.join("\n") + "\n")
  File.write(File.join(output_dir, "bulletin.txt"), bulletin)
  File.write(File.join(output_dir, "metadata.json"), JSON.pretty_generate(metadata) + "\n")
  FileUtils.rm_f([source_vtt_path, source_pdf_path, source_bulletin_path])

  puts "Video: #{video_url}"
  puts "Transcript lines: #{transcript.length}"
  puts "Output: #{output_dir}"
end

main
