import Foundation
import XCTest

enum TestExecutableFixture {
    static func make(named: String, file: StaticString = #filePath, line: UInt = #line) -> URL {
        let targetURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("yt-dlp-fixture-\(named)-\(UUID().uuidString).sh")

        let script = scriptContents(named: named)
        let created = FileManager.default.createFile(
            atPath: targetURL.path,
            contents: Data(script.utf8),
            attributes: [.posixPermissions: 0o755]
        )

        guard created else {
            XCTFail("Failed to create fixture script \(named)", file: file, line: line)
            return URL(fileURLWithPath: "/usr/bin/false")
        }
        return targetURL
    }

    private static func scriptContents(named: String) -> String {
        switch named {
        case "yt-dlp-stub":
            return baseStub(forceNoConcurrent: false)
        case "yt-dlp-stub-no-concurrent":
            return baseStub(forceNoConcurrent: true)
        case "yt-dlp-stub-ignore-signals":
            return """
#!/usr/bin/perl

use strict;
use warnings;

if (@ARGV && $ARGV[0] eq '--help') {
  print "--concurrent-downloads\\n";
  exit 0;
}

$SIG{INT} = 'IGNORE';
$SIG{TERM} = 'IGNORE';
$| = 1;

print "[download] 10.0% of 10.00MiB at 1.00MiB/s ETA 00:09\\n";
while (1) {
  select(undef, undef, undef, 0.1);
}
"""
        case "yt-dlp-stub-hang-help":
            return """
#!/bin/bash

if [[ "$1" == "--help" ]]; then
  sleep 30
  echo "--concurrent-downloads"
  exit 0
fi

echo "[download] 100.0% of 10.00MiB at 1.00MiB/s ETA 00:00"
exit 0
"""
        default:
            return """
#!/bin/bash
echo "Unknown test fixture: \(named)" >&2
exit 1
"""
        }
    }

    private static func baseStub(forceNoConcurrent: Bool) -> String {
        let prefix = forceNoConcurrent ? "export YT_DLP_STUB_NO_CONCURRENT=1\n\n" : ""
        return """
#!/bin/bash

\(prefix)if [[ "$0" == *"no-concurrent"* ]]; then
  export YT_DLP_STUB_NO_CONCURRENT=1
fi

if [[ "$1" == "--help" ]]; then
  if [[ -z "$YT_DLP_STUB_NO_CONCURRENT" ]]; then
    echo "--concurrent-downloads"
  fi
  exit 0
fi

# Simulate flat playlist
if [[ "$*" == *"--flat-playlist"*"--print"*"url"* ]]; then
  if [[ "$*" == *"playlist-slow"* ]]; then
    echo "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"
    echo "https://www.youtube.com/watch?v=o62D7cX3hs4&stub=slow-item-2"
    echo "https://youtu.be/dQw4w9WgXcQ?stub=slow-item-3"
  elif [[ "$*" == *"playlist-stderr"* ]]; then
    echo "WARNING: simulated playlist warning" >&2
    echo "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=v1"
    echo "https://www.youtube.com/watch?v=o62D7cX3hs4&stub=v2"
  elif [[ "$*" == *"playlist-fail"* ]]; then
    echo "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=v1"
    echo "https://www.youtube.com/watch?v=dQw4w9WgXcQ&stub=fail-item"
    echo "https://www.youtube.com/watch?v=o62D7cX3hs4&stub=v2"
  elif [[ "$*" == *"playlist-burst-fail"* ]]; then
    for i in {1..12}; do
      if [[ $i -le 9 ]]; then
        echo "https://www.youtube.com/watch?v=burst$i&stub=burst-fail-$i"
      else
        echo "https://www.youtube.com/watch?v=burst$i&stub=burst-ok-$i"
      fi
    done
  elif [[ "$*" == *"playlist-empty"* ]]; then
    # Return no playlist rows to force single-item fallback behavior.
    exit 0
  else
    echo "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=v1"
    echo "https://www.youtube.com/watch?v=o62D7cX3hs4&stub=v2"
  fi
  exit 0
fi

# Tag each item execution so integration tests can assert how many workers actually started.
echo "BEGIN-ITEM $*"

# Simulate failure for selected URLs
if [[ "$*" == *"fail-item"* ]] || [[ "$*" == *"force-fail"* ]] || [[ "$*" == *"burst-fail-"* ]]; then
  if [[ "$*" == *"burst-fail-"* ]]; then
    sleep 0.05
  fi
  echo "ERROR: simulated failure for test"
  exit 1
fi

if [[ "$*" == *"throttle-fail"* ]]; then
  echo "ERROR: HTTP Error 429: Too Many Requests (simulated throttling)"
  exit 1
fi

if [[ "$*" == *"disk-full"* ]]; then
  echo "ERROR: [Errno 28] No space left on device"
  exit 1
fi

if [[ "$*" == *"permission-denied"* ]]; then
  echo "ERROR: [Errno 13] Permission denied: '/tmp/blocked-output.mp4'"
  exit 1
fi

if [[ "$*" == *"playlist-selection-fail"* ]] && [[ "$*" == *"--playlist-items"* ]]; then
  echo "ERROR: Downloading just a range is possible only for a playlist URL"
  exit 1
fi

# Simulate an EOF tail without newline.
if [[ "$*" == *"eof-tail"* ]]; then
  for i in {1..3}; do
    echo "[download] $((i*30)).0% of 10.00MiB at 1.00MiB/s ETA 00:0$((3-i))"
    sleep 0.01
  done
  printf "TAIL_NO_NEWLINE_MARKER"
  exit 0
fi

# Emit structured prefixed lines that exercise parser branches.
if [[ "$*" == *"prefixed-events"* ]]; then
  echo "before_dl:TITLE=Fixture title"
  echo "download:dl=1048576:tot=4194304:eta=4:spd=262144:pc=25.0%"
  echo "postprocess:pp=merging:pc=99.0%"
  echo "after_move:FILE=/tmp/fake-fixture.mp4"
  exit 0
fi

if [[ "$*" == *"unknown-total"* ]]; then
  echo "before_dl:TITLE=Unknown total fixture"
  echo "download:dl=1048576:tot=unknown:eta=00:04:spd=2.5MiB/s:pc=25.0%"
  echo "after_move:FILE=/tmp/fake-unknown-total.mp4"
  echo "fixture" > /tmp/fake-unknown-total.mp4
  exit 0
fi

# Simulate slow vs. normal download
if [[ "$*" == *"slow-item"* ]]; then
  for i in {1..10}; do
    echo "[download] $((i*10)).0% of 10.00MiB at 1.00MiB/s ETA 00:0$((10-i))"
    sleep 0.15
  done
else
  for i in {1..3}; do
    echo "[download] $((i*30)).0% of 10.00MiB at 1.00MiB/s ETA 00:0$((3-i))"
    sleep 0.01
  done
fi

if [[ "$*" == *"emit-after-move"* ]]; then
  final_file="/tmp/ytdownloaderbar-test-final-$RANDOM.mp4"
  echo "after_move:FILE=$final_file"
  echo "fixture" > "$final_file"
fi

exit 0
"""
    }
}
