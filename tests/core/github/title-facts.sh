# title-facts.sh: the cases for the core's title_facts.py, seen through the
# fake gh: its first GraphQL call answers the folders and the titles, its
# second the rule files' text. tests/run.sh sources this file after lib.sh
# and runs its cases.

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

title_facts() { run python3 "$here/../../../core/github/title_facts.py" "$@"; }

# tf_repo <folders json> <titles json>: GitHub's first answer for the repo:
# the entries of its folders by alias, and its titles, newest first, each as
# [<title>, <author type>].
tf_repo() {
  jq -n --argjson folders "$1" --argjson titles "$2" '{data: {repository: (
    ($folders | with_entries(.value = {entries: [.value[] | {name: ., type: "blob"}]}))
    + {titles: {nodes: [$titles[] | {title: .[0], author: {__typename: .[1]}}]}})}}' > "$FAKE_GH/graphql.1.json"
}

t_tf_rule_lines() {
  # Given: a rule in AGENTS.md, a title check's config with no line that says
  # title, a PR title check in CI, a release workflow that names a title of its
  # own, and six titles by people
  fake_gh
  tf_repo '{"d0": ["AGENTS.md", "README.md"], "d1": ["semantic.yml"], "d3": ["pr-title.yml", "release.yml"]}' \
    '[["one","User"],["two","User"],["three","User"],["four","User"],["five","User"],["six","User"]]'
  jq -n '{data: {repository: {
    f0: {text: "# Agents\nAvoid `fix:` prefixes in PR titles.\n"},
    f1: {text: "titleOnly: true\ntypes: [feature]\n"},
    f2: {text: "uses: amannn/action-semantic-pull-request@v6\ntypes: feat\n"},
    f3: {text: "title: Release v1\n"}}}}' > "$FAKE_GH/graphql.2.json"
  # When
  title_facts acme/shop pr
  # Then
  eq rules '[["AGENTS.md",2,"Avoid `fix:` prefixes in PR titles."],[".github/semantic.yml",1,"types: [feature]"],[".github/workflows/pr-title.yml",1,"types: feat"]]' \
    "$(jq -c '[.rules[] | [.path, .line, (.text | split("\n") | last)]]' <<<"$out")"
}

t_tf_leaves_out_bots() {
  # Given: no rule file, five titles by people, and two by a bot between them
  fake_gh
  tf_repo '{}' '[["Chat: one","User"],["Bump a","Bot"],["Chat: two","User"],["Chat: three","User"],["Bump b","Bot"],["Chat: four","User"],["Chat: five","User"]]'
  # When
  title_facts acme/shop issue
  # Then
  eq facts '{"rules":[],"titles":["Chat: one","Chat: two","Chat: three","Chat: four","Chat: five"]}' "$(jq -c . <<<"$out")"
}

t_tf_too_few() {
  # Given: the same repo with one title by a person less
  fake_gh
  tf_repo '{}' '[["Chat: one","User"],["Bump a","Bot"],["Chat: two","User"],["Chat: three","User"],["Bump b","Bot"],["Chat: four","User"]]'
  # When
  title_facts acme/shop issue
  # Then
  eq exit 0 "$code"
  eq titles '[]' "$(jq -c .titles <<<"$out")"
}

cases=(
  "title facts: gives each title rule with its file and line|t_tf_rule_lines"
  "title facts: leaves out a bot's titles|t_tf_leaves_out_bots"
  "title facts: gives no titles when people wrote fewer than five|t_tf_too_few"
)
