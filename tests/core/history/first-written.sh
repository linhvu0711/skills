# first-written.sh: the cases for the core's history/first_written.py, which
# tags each line old or new against a span start commit.
# tests/run.sh sources this file after lib.sh and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

FW="$here/../../../core/history/first_written.py"

# fw_block: print the three long lines the move cases carry from a.txt to b.txt.
fw_block() {
  printf '%s\n' \
    'the moved block keeps every word of its first long line here' \
    'the moved block keeps every word of its second long line here' \
    'the moved block keeps every word of its third long line here'
}

# fw_moved: a.txt with the block between two short lines, committed, then the
# block cut into a new b.txt and committed. Sets span to the first commit.
fw_moved() {
  repo
  { printf 'head line stays here\n'; fw_block; printf 'tail line stays here\n'; } > a.txt
  git add a.txt; git commit -qm 'add a'
  span="$(git rev-parse HEAD)"
  printf '%s\n' 'head line stays here' 'tail line stays here' > a.txt
  fw_block > b.txt
  git add a.txt b.txt; git commit -qm 'move the block to b'
}

t_fw_moved_line_is_old() {
  # Given: a block of long lines moved from a.txt to b.txt after the span start
  fw_moved
  # When
  run python3 "$FW" "$span" b.txt:2
  # Then
  eq moved "$(printf 'old\t%s' "${span:0:7}")" "$(cut -f2-3 <<<"$out")"
}

t_fw_range_dates_each_line() {
  # Given: a.txt holds one line at the span start; a second line comes in a later commit
  repo
  printf 'first line\n' > a.txt
  git add a.txt; git commit -qm 'add a'
  span="$(git rev-parse HEAD)"
  printf 'second line written later\n' >> a.txt
  git commit -qam 'add a second line'
  # When
  run python3 "$FW" "$span" a.txt:1-2
  # Then
  eq range "$(printf 'old\nnew')" "$(cut -f2 <<<"$out")"
}

t_fw_uncommitted_line_is_new() {
  # Given: a.txt holds one line at the span start; a second line is on disk only
  repo
  printf 'first line\n' > a.txt
  git add a.txt; git commit -qm 'add a'
  span="$(git rev-parse HEAD)"
  printf 'not committed\n' >> a.txt
  # When
  run python3 "$FW" "$span" a.txt:2
  # Then
  eq uncommitted "$(printf 'new\t-')" "$(cut -f2-3 <<<"$out")"
}

# fw_edited <new text>: a.txt holds the fox line at the span start; a later
# commit changes it to <new text>. Sets span to the first commit.
fw_edited() {
  repo
  printf 'the quick brown fox jumps over the lazy dog\n' > a.txt
  git add a.txt; git commit -qm 'add a'
  span="$(git rev-parse HEAD)"
  printf '%s\n' "$1" > a.txt
  git commit -qam 'change the line'
}

t_fw_word_dropped_is_old() {
  # Given: one word dropped from a line after the span start
  fw_edited 'the quick brown fox jumps over the dog'
  # When
  run python3 "$FW" "$span" a.txt:1
  # Then
  eq dropped old "$(cut -f2 <<<"$out")"
}

t_fw_moved_and_edited_is_old() {
  # Given: the block moved to b.txt, then one word of its first line changed
  fw_moved
  sed 's/keeps every word of its first/holds every word of its first/' b.txt > b.new; mv b.new b.txt
  git commit -qam 'change one word'
  # When
  run python3 "$FW" "$span" b.txt:1
  # Then
  eq edited "$(printf 'old\t%s' "${span:0:7}")" "$(cut -f2-3 <<<"$out")"
}

t_fw_rewritten_is_new() {
  # Given: a line rewritten after the span start, no word kept
  fw_edited 'a slow red cat sleeps all day'
  # When
  run python3 "$FW" "$span" a.txt:1
  # Then
  eq rewritten "$(printf 'new\t%s' "$(git rev-parse --short=7 HEAD)")" "$(cut -f2-3 <<<"$out")"
}

t_fw_added_copy_is_new() {
  # Given: one edit changes a word of the old line and adds a near copy below it
  fw_edited "$(printf 'the quick brown fox jumps over the lazy cat\nthe quick brown fox jumps over the lazy cow')"
  # When
  run python3 "$FW" "$span" a.txt:1-2
  # Then
  eq copy "$(printf 'old\nnew')" "$(cut -f2 <<<"$out")"
}

cases=(
  "tags a line moved to another file as old|t_fw_moved_line_is_old"
  "dates each line of a range|t_fw_range_dates_each_line"
  "tags a line not committed yet as new|t_fw_uncommitted_line_is_new"
  "tags a line with one word dropped as old|t_fw_word_dropped_is_old"
  "tags a moved line with one word changed as old|t_fw_moved_and_edited_is_old"
  "tags a rewritten line as new|t_fw_rewritten_is_new"
  "tags a near copy added beside an edited line as new|t_fw_added_copy_is_new"
)
