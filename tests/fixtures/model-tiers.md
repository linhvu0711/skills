# Test tier file

The tier tables the tests read. They hold today's models; a model swap in the live file leaves them as they are.

```tsv
tier	claude	codex	antigravity
1	claude-haiku-5-5 high	gpt-6.1-terra low	none
2	claude-sonnet-5-5 high	gpt-6.1-terra medium	gemini-4-neon low
3	claude-opus-5-5 high	gpt-6.2-sol medium	gemini-4-neon medium
4	claude-fable-5-2 high	gpt-6.2-astra high	gemini-4-neon high
```

```tsv
row	claude	codex	antigravity
1 no	claude	codex	claude
1 yes	claude	codex	claude
2 no	claude	codex	antigravity
2 yes	claude	codex	antigravity
3 no	claude	codex	antigravity
3 yes	antigravity, claude	claude, codex	claude, antigravity
4 no	claude	codex	antigravity
4 yes	antigravity, claude	claude, codex	claude, antigravity
```

```tsv
company	in use
claude	yes
codex	no
antigravity	yes
```

Small-ship switch: antigravity gemini-4-neon
