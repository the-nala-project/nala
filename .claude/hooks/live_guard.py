#!/usr/bin/env python3
"""PreToolUse hook: refuses direct changes to live. They go through infra/envs/live/mutate.sh or a script that calls
mutate_guard (backups by BJ's rule of Dec 14 2026, CLAUDE.md rule 1). Any error here blocks (exit 2)."""
import json, re, sys
try:
    cmd = json.load(sys.stdin).get("tool_input", {}).get("command", "") or ""
    lead = r"^(?:\s|[({\"'`$!]|\w+=(?:\$\([^)]*\)|\S*)\s|(?:sudo|exec|time|do|then|else|if|while|nohup|env|eval|xargs)\s|(?:ba|z)?sh\s+-l?c\s|cd\s+\S+\s)*(?:\S*/)?"
    AZ = r"az\s.*\b(create|update|delete|restart|start|stop|set|upload|upload-batch|copy|purge|add|remove|execute|activate|deactivate|bind|import|restore|renew|regenerate|rotate|up|deploy|upgrade|exec|migrate|invoke|delete-batch)\b"
    rules = [(r"terraform\b.*\b(apply|destroy|import|taint|untaint|state\s+(rm|mv|push))\b", "terraform change"), (AZ, "Azure change"),
             (r"git\s+(?:-C\s+\S+\s+)?push\b", "git push"), (r"gh\s+(workflow\s+run|run\s+rerun)\b", "GitHub workflow"),
             (r"sqlx\s+(migrate\s+(run|revert)|database\s+(drop|reset))\b", "migration"),
             (r"cargo\b.*\bcollector\b.*--commit\b", "collector --commit"), (r"collector\b.*--commit\b", "collector --commit"),
             (r"curl\b.*(-X\s*(POST|PUT|PATCH|DELETE)|--data|\s-d\s).*(cloudflare|stripe|azure)\.com", "outside-service change"),
             (r"db/curation/replay\.sh\s+import", "curation import"), (r"db/rebuild_prod_steps\.sh", "full load")]
    stage = "nala_stage" in cmd and not re.search(r"admin_url\s+(nala|postgres)\b(?!_)", cmd)
    live_db = re.search(r"admin_url(\s+(nala|postgres)\b(?!_)|\s*\))|postgres\.database\.azure\.com(:\d+)?/(nala|postgres)\b(?!_)", cmd)
    writes = re.search(r"\b(insert\s+into|update\s+\S+\s+set|delete\s+from|truncate|drop|alter|create|grant|revoke|copy\s+\S+(\s*\([^)]*\))?\s+from|refresh\s+materialized|select\s+gold\.split\w*)\b|read_only|\s-f\s|\s--file|<", cmd, re.I)
    why = None
    if re.search(r"NALA_BACKUP_RUN|\.mutation_", cmd) and not re.match(r"^\s*(git|grep|cat|sed -n|ls)\b", cmd): why = "touches the guard's own marker"
    if re.search(r"REBUILD_DATA=1", cmd) or (re.search(r"(^|[;&|]\s*|bash\s+)(\S*/)?release\.sh", cmd) and "POINT=1" not in cmd): why = why or "a full data load (needs BJ's exact permission);"
    for seg in re.split(r"&&|\|\||[;|\n&]", cmd):
        if why: break
        if re.search(lead + r"infra/envs/live/[\w]+\.sh\b", seg) or re.search(lead + r"(?:\./)?mutate\.sh\b", seg): continue   # these take the backups the rule asks for
        for pat, name in rules:
            if re.search(lead + pat, seg, re.S) and not (stage and name in ("migration", "collector --commit", "curation import")):
                if name == "Azure change" and re.search(r"\b(show|list|login|logout|version|--help)\b", seg) and not re.search(r"\b(delete|update|create)\b", seg): continue
                why = name; break
        if not why and re.search(lead + r"(psql|pg_restore)\b", seg) and live_db and writes: why = "write to the live database"
    if why:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
          "permissionDecisionReason": f"BJ's rule: {why} on live goes through infra/envs/live/mutate.sh <command>, which takes the backup the rule asks for (and only on BJ's word)."}}))
except Exception as e:
    print(f"live_guard hook error, blocked: {e}", file=sys.stderr); sys.exit(2)
