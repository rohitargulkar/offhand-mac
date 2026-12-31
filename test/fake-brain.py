#!/usr/bin/env python3
"""A stand-in for the claude and codex programs. Unlike the one in voice-flow-test.sh, it really uses Offhand's tool server,
which the tests run in dry-run mode: nothing is clicked or typed. What it does depends on words in the task. $D/calls gets
one line per run, tool list and tool call."""
import json, os, re, subprocess, sys, time

args = sys.argv[1:]
if args[0] in ("auth", "login"):
    print('{"loggedIn":true,"orgName":"stand-in (test)"}' if args[0] == "auth" else "Logged in using a stand-in (test)")
    sys.exit()
D = os.environ["D"]
gpt = args[0] == "exec"
def after(name):
    return args[args.index(name) + 1] if name in args else ""
model, effort = after("-m") or after("--model"), after("--effort")
resume = "resume" if (gpt and args[1] == "resume") or "--resume" in args else "new"
if gpt:
    conf = dict(a.split("=", 1) for a in args if a.startswith("mcp_servers.mac."))
    server_args = json.loads(conf["mcp_servers.mac.args"])
    server_env = dict((k, json.loads(v)) for k, v in re.findall(r'(\w+)=("(?:[^"\\]|\\.)*")', conf["mcp_servers.mac.env"]))
else:
    conf = json.load(open(after("--mcp-config")))["mcpServers"]["mac"]
    server_args, server_env = conf["args"], conf["env"]
assert server_env.get("OFFHAND_DRY_RUN") == "1" and server_env.get("OFFHAND_FAKE_SCREEN"), "only in dry-run mode"
stream = after("--input-format") == "stream-json"
if stream:                                  # Claude's program: the task is a line of JSON, and the input stays open
    line = sys.stdin.readline()
    if not line:
        sys.exit()                          # started early, and not needed
    task = json.loads(line)["message"]["content"]
else:
    task = sys.stdin.read()
def flag(name):
    return os.path.exists(D + "/" + name)
def note(file, line):
    with open(D + "/" + file, "a") as f:
        f.write(line + "\n")
note("tasks", task)
notes = "Write only these notes" in task
note("calls", "run %s %s %s%s" % (model, effort, resume, " notes" if notes else ""))
out = lambda o: print(json.dumps(o), flush=True)
def words(text):
    out({"type": "item.completed", "item": {"type": "agent_message", "text": text}} if gpt else
        {"type": "assistant", "message": {"content": [{"type": "text", "text": text}]}})
def hello():
    out({"type": "thread.started", "thread_id": "t1"} if gpt else
        {"type": "system", "subtype": "init", "session_id": "t1", "model": model, "mcp_servers": [{"name": "mac", "status": "connected"}]})
def bye(text="All done."):
    words(text)
    out({"type": "turn.completed"} if gpt else {"type": "result", "subtype": "success", "is_error": False, "result": text})
    if stream:                              # like the real one: it only ends when its input does, and until then you can say more
        later = sys.stdin.readline()
        if later:
            said = json.loads(later)["message"]["content"]
            note("tasks", said)
            note("calls", "heard %s: %s" % (model, said))
            out({"type": "user", "isReplay": True, "message": {"role": "user", "content": said}})
            scroll(1)
            bye("Also done.")
    sys.exit()
if resume == "resume" and "take over the task" in task and flag("no-takeover"):
    sys.exit(3)
if "take over the task" in task and flag("slow-takeover"):
    time.sleep(8)
hello()
if stream:
    out({"type": "user", "isReplay": True, "message": {"role": "user", "content": task}})
if notes:
    bye("Stopped." if flag("no-notes") else "Clicked Menu, then came to Send. Send is not done yet, everything else is.")

server = subprocess.Popen(["/usr/bin/osascript"] + server_args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          env={**os.environ, **server_env}, text=True, bufsize=1)
count = 0
def ask(method, params):
    global count
    count += 1
    server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": count, "method": method, "params": params}) + "\n")
    return json.loads(server.stdout.readline())["result"]
ask("initialize", {"protocolVersion": "2025-06-18"})
tools = {t["name"]: t for t in ask("tools/list", {})["tools"]}
ways = tools["change_effort"]["inputSchema"]["properties"]["direction"]["enum"] if "change_effort" in tools else ["none"]
note("calls", "tools " + ",".join(ways))
def use(tool, say, **a):
    global count
    key = "c%d" % count
    if gpt:
        out({"type": "item.started", "item": {"id": key, "type": "mcp_tool_call", "tool": tool, "arguments": a}})
    else:
        out({"type": "assistant", "message": {"usage": {"input_tokens": 3000}, "content": [{"type": "tool_use", "id": key, "name": "mcp__mac__" + tool, "input": a}]}})
    r = ask("tools/call", {"name": tool, "arguments": a})
    text = " ".join(c.get("text", "") for c in r["content"]).replace("\n", " ")
    note("calls", "%s %s -> %s" % (model, say, text[:200]))
    return key, r, text
def tell(key, r):
    failed = bool(r.get("isError"))
    content = [c if c["type"] == "text" else {"type": "image", "data": ""} for c in r["content"]]
    out({"type": "item.completed", "item": {"id": key, "type": "mcp_tool_call", "tool": "x", "status": "failed" if failed else "completed", "result": {"content": content}}} if gpt else
        {"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": key, "is_error": failed, "content": content}]}})
def do(tool, say, **a):
    key, r, text = use(tool, say, **a)
    if "Offhand now changes" in text:      # an AI that doesn't listen: it tries one more step at once
        tell(*use("click", "click After", x=5, y=5, target="After")[:2])
        if flag("quiet-end"):               # and one that then ends by itself, before anybody stops it
            bye()
        tell(key, r)
        time.sleep(20)
        sys.exit(1)
    tell(key, r)
    return text
def scroll(n):
    for _ in range(n):
        do("scroll", "scroll", x=10, y=10, direction="down", amount=3)
        time.sleep(0.03)

if "endless" in task and "greedy" in task:
    note("long", "")
going_on = "Go on with the task." in task
if "greedy" in task or (going_on and "effort for this task is now high" in task):
    if "more" in ways:
        do("change_effort", "more", direction="more", reason="this is hard")
if "lowering" in task and "less" in ways:
    do("change_effort", "less", direction="less", reason="only simple steps left")
if "effort for this task is now high" in task and server_env.get("OFFHAND_MORE", "") == "" and flag("long"):
    scroll(30)
if flag("long") and going_on and "is now medium" in task:
    os.remove(D + "/long")
if going_on or "greedy" in task or "lowering" in task or "plain" in task or "asking" in task:
    scroll(1)
elif "risky" in task:
    do("click", "click Menu", x=20, y=20, target="Menu")
    do("click", "click Send", x=30, y=30, target="Send button")
elif "stuck" in task:
    do("no_such_tool", "nonsense")
    do("no_such_tool", "nonsense")
    time.sleep(1)
    scroll(3)
elif "jammed" in task:
    for _ in range(3):
        do("no_such_tool", "nonsense")
        scroll(1)
    time.sleep(1)
    scroll(3)
elif "endless" in task:
    scroll(30)
elif "lazy" in task:
    for _ in range(40):
        scroll(1)
        time.sleep(0.4)
bye()
