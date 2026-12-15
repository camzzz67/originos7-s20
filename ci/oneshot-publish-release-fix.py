import io

p = "tools/release/publish-release.sh"
s = io.open(p, encoding="utf-8").read()
if "RID=$(gh release view" not in s:
    old = ('API_JSON=""\n'
           'for try in 1 2 3 4 5; do\n'
           '  API_JSON=$(gh api "repos/$SLUG/releases/tags/$TAG" 2>/dev/null) && [ -n "$API_JSON" ] && break\n'
           '  say "   API try $try failed, retrying in 15 s"\n'
           '  sleep 15\n'
           'done\n')
    new = ('API_JSON=""\n'
           '# releases/tags/<tag> answers 404 while the release is still a draft: read the\n'
           '# draft by its numeric id, and keep the tag endpoint as the fallback.\n'
           'RID=$(gh release view "$TAG" --repo "$SLUG" --json databaseId --jq .databaseId 2>/dev/null || true)\n'
           'for try in 1 2 3 4 5; do\n'
           '  if [ -n "$RID" ]; then\n'
           '    API_JSON=$(gh api "repos/$SLUG/releases/$RID" 2>/dev/null) && [ -n "$API_JSON" ] && break\n'
           '  else\n'
           '    API_JSON=$(gh api "repos/$SLUG/releases/tags/$TAG" 2>/dev/null) && [ -n "$API_JSON" ] && break\n'
           '  fi\n'
           '  say "   API try $try failed, retrying in 15 s"\n'
           '  sleep 15\n'
           'done\n')
    assert old in s
    s = s.replace(old, new, 1)

if 'say "url: $PAGE"' not in s:
    old = 'say\nsay "PUBLISHED: $PAGE"'
    assert old in s
    s = s.replace(old, 'say "url: $PAGE"\nsay\nsay "PUBLISHED: $PAGE"', 1)

io.open(p, "w", encoding="utf-8").write(s)
print("patched", p, len(s))
