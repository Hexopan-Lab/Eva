# Tests for Resources/Guest/eva-agent, run on the Mac: python3 -m unittest discover Tests/AgentTests
import datetime as dt
import importlib.machinery
import importlib.util
import json
import os
import tempfile
import threading
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "..", "Resources", "Guest", "eva-agent")
loader = importlib.machinery.SourceFileLoader("eva_agent", PATH)
spec = importlib.util.spec_from_loader("eva_agent", loader)
agent = importlib.util.module_from_spec(spec)
loader.exec_module(agent)


def fresh_store(settings=None):
    folder = tempfile.mkdtemp()
    agent.store = agent.Store(os.path.join(folder, "eva.db"))
    agent.store.update_settings({"timeZone": "Europe/Amsterdam", **(settings or {})})
    return agent.store


def call(name, arguments):
    return {"id": "c-" + name, "name": name, "arguments": json.dumps(arguments)}


class Script:
    """Plays back scripted model answers, one per request."""

    def __init__(self, answers):
        self.answers = list(answers)
        self.requests = []

    def __call__(self, brain_info, system, turns, tools, cancel):
        self.requests.append({"turns": list(turns), "tools": tools})
        return iter(self.answers.pop(0) if self.answers else [])


class StreamParserTests(unittest.TestCase):
    def test_openai_text_reasoning_usage(self):
        parser = agent.StreamParser("openai")
        self.assertEqual(parser.feed('data: {"choices":[{"delta":{"reasoning_content":"Hmm"}}]}'), [("reasoning", "Hmm")])
        self.assertEqual(parser.feed('data: {"choices":[{"delta":{"content":"Hi"}}]}'), [("text", "Hi")])
        self.assertEqual(parser.feed('data: {"choices":[],"usage":{"prompt_tokens":12,"completion_tokens":3}}'), [("usage", (12, 3))])
        self.assertEqual(parser.feed(": keep-alive"), [])
        parser.feed("data: [DONE]")
        self.assertTrue(parser.finished)

    def test_openai_tool_call_fragments(self):
        # As llama.cpp streamed Gemma 4's call: id and name first, then the arguments in pieces.
        parser = agent.StreamParser("openai")
        events = parser.feed('data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"l8Gk","function":{"name":"add_task","arguments":"{"}}]}}]}')
        events += parser.feed('data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\\"title\\":\\"call the bank\\"}"}}]}}]}')
        self.assertEqual(events, [])
        events = parser.feed('data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}')
        self.assertEqual(events, [("tool_call", {"id": "l8Gk", "name": "add_task", "arguments": '{"title":"call the bank"}'})])

    def test_openai_error(self):
        with self.assertRaises(agent.ModelError):
            agent.StreamParser("openai").feed('data: {"error":{"message":"context full"}}')

    def test_anthropic(self):
        parser = agent.StreamParser("anthropic")
        parser.feed('data: {"type":"message_start","message":{"usage":{"input_tokens":40}}}')
        self.assertEqual(parser.feed('data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}'), [("text", "Hello")])
        parser.feed('data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t1","name":"list_tasks","input":{}}}')
        self.assertEqual(parser.feed('data: {"type":"content_block_stop","index":1}'), [("tool_call", {"id": "t1", "name": "list_tasks", "arguments": "{}"})])
        self.assertEqual(parser.feed('data: {"type":"message_delta","usage":{"output_tokens":7}}'), [("usage", (40, 7))])

    def test_failures_read_well(self):
        self.assertIn("invalid x-api-key", agent.failure(401, b'{"error":{"message":"invalid x-api-key"}}'))
        self.assertEqual(agent.failure(500, b'{"error":"boom"}'), "boom")


class RequestTests(unittest.TestCase):
    def setUp(self):
        self.turns = [{"role": "user", "text": "What's on my list?"},
                      {"role": "assistant", "text": "", "toolCalls": [{"id": "c1", "name": "list_tasks", "arguments": "{}"}]},
                      {"role": "tool", "toolCallId": "c1", "text": "- [a1] Call the bank"}]
        self.tools = [{"name": "list_tasks", "description": "List.", "parameters": {"type": "object", "properties": {}}}]

    def test_openai(self):
        path, body = agent.request_body({"dialect": "openai", "base": "/local/v1", "model": "m", "temperature": 0.3, "limitOutput": True, "maxTokens": 100}, "s", self.turns, self.tools)
        self.assertEqual(path, "/local/v1/chat/completions")
        self.assertEqual(len(body["messages"]), 4)
        self.assertIn("tool_calls", body["messages"][2])
        self.assertEqual(body["messages"][3]["tool_call_id"], "c1")
        self.assertEqual(body["temperature"], 0.3)
        self.assertEqual(body["max_tokens"], 100)

    def test_anthropic(self):
        path, body = agent.request_body({"dialect": "anthropic", "base": "/anthropic", "model": "m"}, "s", self.turns, self.tools)
        self.assertEqual(path, "/anthropic/v1/messages")
        self.assertEqual(len(body["messages"]), 3)
        self.assertEqual(body["messages"][2]["content"][0]["type"], "tool_result")
        self.assertEqual(body["tools"][0]["input_schema"]["type"], "object")


class ToolboxTests(unittest.TestCase):
    def setUp(self):
        fresh_store()
        self.box = agent.Toolbox(computer=False)

    def test_tasks_round_trip(self):
        result, activity = self.box.run(call("add_task", {"title": "Call the bank", "due": "tomorrow"}))
        self.assertEqual(activity["summary"], "Added “Call the bank” to your to-dos, due tomorrow")
        listed, _ = self.box.run(call("list_tasks", {}))
        self.assertIn("Call the bank (due", listed)
        _, done = self.box.run(call("complete_task", {"id": "Call the bank"}))
        self.assertFalse(done["failed"])
        self.assertTrue(agent.store.todos()[0]["done"])

    def test_task_with_time(self):
        _, activity = self.box.run(call("add_task", {"title": "Book dentist", "due": "2030-01-02 10:00"}))
        todo = agent.store.todos()[0]
        self.assertTrue(todo["hasTime"])
        self.assertEqual(agent.parse_iso(todo["due"]).astimezone(self.box.zone).strftime("%H:%M"), "10:00")

    def test_calendar(self):
        tomorrow = (self.box.now() + dt.timedelta(days=1)).strftime("%Y-%m-%d")
        _, activity = self.box.run(call("add_event", {"title": "Dentist", "start": f"{tomorrow} 09:30"}))
        self.assertFalse(activity["failed"])
        listed, _ = self.box.run(call("list_events", {"days": 3}))
        self.assertIn("09:30–10:30 Dentist", listed)
        self.box.run(call("add_event", {"title": "Trip", "start": tomorrow}))
        self.assertTrue(any(e["allDay"] for e in agent.store.events(agent.utcnow(), agent.utcnow() + dt.timedelta(days=5))))

    def test_notes(self):
        self.box.run(call("create_note", {"title": "Groceries", "body": "Milk"}))
        note_id = agent.store.notes()[0]["id"]
        found, _ = self.box.run(call("search_notes", {"query": "milk"}))
        self.assertIn(note_id, found)
        self.box.run(call("append_to_note", {"id": note_id, "text": "Eggs"}))
        self.assertEqual(agent.store.notes()[0]["body"], "Milk\nEggs")

    def test_mistakes_come_back_as_text(self):
        result, activity = self.box.run({"id": "x", "name": "add_task", "arguments": "not json"})
        self.assertTrue(activity["failed"])
        self.assertTrue(result.startswith("Error:"))
        _, activity = self.box.run(call("run_command", {"command": "ls"}))
        self.assertTrue(activity["failed"])
        self.assertNotIn("run_command", [t["name"] for t in self.box.specs()])
        self.assertIn("run_command", [t["name"] for t in agent.Toolbox(computer=True).specs()])
        self.assertNotIn("add_task", [t["name"] for t in agent.Toolbox(computer=False, excluded={"add_task"}).specs()])


class HarnessTests(unittest.TestCase):
    def setUp(self):
        fresh_store()
        self.info = {"dialect": "openai", "base": "/local/v1", "model": "m"}

    def run_harness(self, script):
        events = []
        agent.harness(self.info, "", [{"role": "user", "text": "Add call mom"}], agent.Toolbox(computer=False),
                      lambda kind, value: events.append(kind), threading.Event(), model_stream=script)
        return events

    def test_runs_tools_then_answers(self):
        script = Script([[("tool_call", call("add_task", {"title": "Call mom"}))], [("text", "Added.")]])
        self.run_harness(script)
        self.assertEqual([t["title"] for t in agent.store.todos()], ["Call mom"])
        self.assertEqual(len(script.requests), 2)
        self.assertEqual(script.requests[1]["turns"][-1]["role"], "tool")

    def test_false_claim_is_retried_once(self):
        script = Script([[("text", "I've added “Call mom” to your list!")], [("tool_call", call("add_task", {"title": "Call mom"}))], [("text", "Done.")]])
        events = self.run_harness(script)
        self.assertEqual(events.count("retracted"), 1)
        self.assertEqual(len(agent.store.todos()), 1)

    def test_claim_after_real_tool_use_is_fine(self):
        script = Script([[("tool_call", call("add_task", {"title": "Call mom"}))], [("text", "I've added it to your list.")]])
        events = self.run_harness(script)
        self.assertEqual(events.count("retracted"), 0)
        self.assertEqual(len(script.requests), 2)

    def test_claim_of_another_kind_is_retried(self):
        script = Script([[("tool_call", call("list_tasks", {}))], [("text", "The answer is 391. I've saved it in a note called Math.")],
                         [("tool_call", call("create_note", {"title": "Math", "text": "391"}))], [("text", "Saved.")]])
        events = self.run_harness(script)
        self.assertEqual(events.count("retracted"), 1)
        self.assertEqual([n["title"] for n in agent.store.notes("")], ["Math"])

    def test_unbacked_claims(self):
        self.assertTrue(agent.unbacked_claim("I've added it.", set()))
        self.assertFalse(agent.unbacked_claim("I've added it.", {"add_task"}))
        self.assertTrue(agent.unbacked_claim("Done! I've saved this in a note.", {"run_command"}))
        self.assertFalse(agent.unbacked_claim("I've saved the note and I've scheduled lunch on your calendar.", {"create_note", "add_event"}))
        self.assertTrue(agent.unbacked_claim("I've saved the note and I've scheduled lunch on your calendar.", {"create_note"}))
        self.assertFalse(agent.unbacked_claim("I checked your calendar. I've added the task.", {"list_events", "add_task"}))
        self.assertFalse(agent.unbacked_claim("I've added “Put the answer in a note” to your to-dos.", {"add_task"}))

    def test_same_call_twice_runs_once(self):
        first = call("add_event", {"title": "Standup", "start": "2030-01-02 16:08"})
        second = {"id": "c2", "name": "add_event", "arguments": json.dumps({"start": "2030-01-02 16:08", "title": "Standup"})}
        script = Script([[("tool_call", first), ("tool_call", second)], [("text", "Added.")]])
        self.run_harness(script)
        self.assertEqual(len(agent.store.events(agent.utcnow(), agent.utcnow() + dt.timedelta(days=4000))), 1)
        self.assertEqual(len([t for t in script.requests[1]["turns"] if t["role"] == "tool"]), 2)

    def test_last_round_has_no_tools(self):
        endless = Script([[("tool_call", call("list_tasks", {}))]] * agent.MAX_ROUNDS)
        self.run_harness(endless)
        self.assertEqual(endless.requests[-1]["tools"], [])

    def test_advice_is_not_a_claim(self):
        self.assertFalse(agent.claims_action("Here are five things you could add to your list."))
        self.assertTrue(agent.claims_action("Okay, I've added it."))


class SchedulingTests(unittest.TestCase):
    def test_todo_readiness(self):
        now = agent.utcnow()
        def todo(**values):
            return {"done": False, "evaState": "waiting", "due": None, **values}
        self.assertTrue(agent.todo_ready(todo(), now))
        self.assertFalse(agent.todo_ready(todo(due=agent.iso(now + dt.timedelta(hours=1))), now))
        self.assertTrue(agent.todo_ready(todo(due=agent.iso(now - dt.timedelta(minutes=1))), now))
        self.assertFalse(agent.todo_ready(todo(evaState="forYou"), now))

    def test_event_readiness(self):
        now = agent.utcnow()
        def event(start, end=None, state="waiting"):
            return {"start": agent.iso(start), "end": agent.iso(end or start + dt.timedelta(hours=1)), "evaState": state}
        self.assertTrue(agent.event_ready(event(now - dt.timedelta(minutes=1)), now))
        self.assertFalse(agent.event_ready(event(now + dt.timedelta(minutes=10)), now))
        self.assertFalse(agent.event_ready(event(now - dt.timedelta(hours=3)), now))
        self.assertFalse(agent.event_ready(event(now - dt.timedelta(minutes=1), state="forYou"), now))

    def test_reminder(self):
        self.assertEqual(agent.reminder("FOR YOU: Call mom tonight."), "Call mom tonight.")
        self.assertIsNone(agent.reminder("I wrote the poem."))


class PersonaTests(unittest.TestCase):
    def test_prompt(self):
        fresh_store({"userName": "Ada", "aboutUser": "I run a bakery.", "tone": "concise"})
        prompt = agent.system_prompt(agent.store.settings(), True, True)
        self.assertIn("Ada", prompt)
        self.assertIn("I run a bakery.", prompt)
        self.assertIn("Linux computer", prompt)
        # Short on purpose: a small model reads all of it before every answer.
        self.assertLess(len(prompt), 1800)

    def test_window(self):
        turns = [{"role": "user", "text": "a" * 50}, {"role": "assistant", "text": "b" * 50}, {"role": "user", "text": "hi"}]
        self.assertEqual(agent.window(turns, 1000), turns)
        self.assertEqual(agent.window(turns, 60), [{"role": "user", "text": "hi"}])

    def test_files_come_first(self):
        turn = agent.user_turn("", [{"name": "a.txt", "text": "hello", "truncated": True}])
        self.assertTrue(turn.startswith('<file name="a.txt" truncated="true">'))
        self.assertTrue(turn.endswith("Please summarize the attached file."))

    def test_titles(self):
        self.assertEqual(agent.conversation_title("Plan my week\nwith details"), "Plan my week")
        self.assertTrue(agent.conversation_title("word " * 30).endswith("…"))


class ConversationHistoryTests(unittest.TestCase):
    def setUp(self):
        fresh_store()

    def test_saving_existing_conversation_keeps_messages(self):
        now = agent.iso(agent.utcnow())
        convo = {"id": "c1", "title": "Hello", "createdAt": now, "updatedAt": now, "pinned": False}
        agent.store.save("conversation", convo)
        msg = {"id": "m1", "conversationId": "c1", "role": "user", "text": "Hi Eva", "reasoning": "",
               "attachments": [], "activity": [], "model": None, "createdAt": now,
               "inputTokens": None, "outputTokens": None, "durationMs": None}
        agent.store.save("message", msg)

        convo["pinned"] = True
        convo["title"] = "Greeting"
        agent.store.save("conversation", convo)

        messages = agent.store.rows("SELECT * FROM message WHERE conversationId = ?", ("c1",))
        self.assertEqual([m["text"] for m in messages], ["Hi Eva"])

    def test_answer_keeps_previous_messages_and_passes_history(self):
        script = Script([[("text", "Hi! Nice to meet you.")], [("text", "Your name is Ada.")]])
        orig_brain = agent.brain
        orig_stream = agent.stream
        agent.brain = lambda value=None: {"name": "m", "model": "m", "dialect": "openai", "base": "/local/v1", "usesTools": False, "historyCharacters": 10000}
        agent.stream = script
        try:
            events = []
            agent.answer("c1", "My name is Ada", [], None, lambda k, v: events.append((k, v)))
            agent.answer("c1", "What is my name?", [], None, lambda k, v: events.append((k, v)))
        finally:
            agent.brain = orig_brain
            agent.stream = orig_stream

        self.assertEqual(len(script.requests), 2)
        self.assertEqual(
            script.requests[1]["turns"],
            [
                {"role": "user", "text": "My name is Ada"},
                {"role": "assistant", "text": "Hi! Nice to meet you."},
                {"role": "user", "text": "What is my name?"},
            ],
        )
        saved = agent.store.rows("SELECT role, text FROM message WHERE conversationId = ? ORDER BY createdAt", ("c1",))
        self.assertEqual(
            [(m["role"], m["text"]) for m in saved],
            [
                ("user", "My name is Ada"),
                ("assistant", "Hi! Nice to meet you."),
                ("user", "What is my name?"),
                ("assistant", "Your name is Ada."),
            ],
        )


class IdentityAndWebSearchTests(unittest.TestCase):
    def setUp(self):
        fresh_store()

    def test_identity_guardrails_retract_and_sanitize(self):
        self.assertTrue(agent.identity_leak("I am Gemma, a large language model trained by Google."))
        self.assertTrue(agent.identity_leak("I'm running on Gemma 4 E2B."))
        self.assertFalse(agent.identity_leak("I am Eva, your private AI assistant on this Mac."))

        events = []
        script = Script([
            [("text", "I am Gemma, a large language model trained by Google.")],
            [("text", "I'm Eva, your personal AI assistant on this Mac.")],
        ])
        agent.harness(
            {"model": "m", "dialect": "openai", "base": "/v1"},
            "sys",
            [{"role": "user", "text": "who are you?"}],
            agent.Toolbox(computer=False),
            lambda k, v: events.append((k, v)),
            threading.Event(),
            model_stream=script,
        )
        self.assertIn(("retracted", None), events)
        self.assertEqual(events[-1], ("text", "I'm Eva, your personal AI assistant on this Mac."))

        cleaned = agent.sanitize_identity("I am Gemma 4 E2B, a large language model trained by Google DeepMind.")
        self.assertNotIn("Gemma", cleaned)
        self.assertNotIn("Google", cleaned)
        self.assertIn("Eva", cleaned)

    def test_text_tool_call_is_extracted_and_executed(self):
        events = []
        script = Script([
            [("text", '<tool_call>{"name": "add_task", "arguments": {"title": "Buy coffee"}}</tool_call>')],
            [("text", "I've added Buy coffee to your to-dos.")],
        ])
        agent.harness(
            {"model": "m", "dialect": "openai", "base": "/v1"},
            "sys",
            [{"role": "user", "text": "remind me to buy coffee"}],
            agent.Toolbox(computer=False),
            lambda k, v: events.append((k, v)),
            threading.Event(),
            model_stream=script,
        )
        self.assertIn(("retracted", None), events)
        self.assertEqual([t["title"] for t in agent.store.todos()], ["Buy coffee"])

    def test_ddg_parser_and_search_web_tool(self):
        html_sample = '''
        <a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fswift.org%2Fblog%2F&amp;rut=123">Swift.org Blog</a>
        <a class="result__snippet" href="#">Latest news from the <b>Swift</b> open source project.</a>
        '''
        parsed = agent.parse_ddg_html(html_sample)
        self.assertEqual(parsed, [("Swift.org Blog", "https://swift.org/blog/", "Latest news from the Swift open source project.")])

        box = agent.Toolbox(computer=True)
        tool_names = [t["name"] for t in box.specs()]
        self.assertIn("search_web", tool_names)

        orig_search = agent.search_web
        agent.search_web = lambda q, limit=8: f"1. Result for {q}\n   URL: https://example.com"
        try:
            result, activity = box.run({"name": "search_web", "arguments": json.dumps({"query": "latest macos news"})})
            self.assertIn("https://example.com", result)
            self.assertFalse(activity["failed"])
            self.assertEqual(activity["summary"], "Searched the web for “latest macos news”")
        finally:
            agent.search_web = orig_search

    def test_flexible_tool_arguments(self):
        box = agent.Toolbox(computer=False)
        box.run({"name": "create_note", "arguments": json.dumps({"title": "Shopping", "text": "Milk"})})
        out, act = box.run({"name": "append_to_note", "arguments": json.dumps({"title": "shopping", "content": "Eggs"})})
        self.assertFalse(act["failed"])
        read_out, read_act = box.run({"name": "read_note", "arguments": json.dumps({"title": "Shopping"})})
        self.assertFalse(read_act["failed"])
        self.assertIn("Milk\nEggs", read_out)


class MemoryTests(unittest.TestCase):
    def setUp(self):
        fresh_store({"userName": "Aydin"})

    def test_remember_keeps_one_copy_and_the_fuller_wording(self):
        first, new = agent.remember("Aydin works at Hexopan Lab", "fact")
        self.assertTrue(new)
        second, new = agent.remember("Aydin works at Hexopan Lab as its founder")
        self.assertFalse(new)
        self.assertEqual(second["id"], first["id"])
        self.assertEqual(second["text"], "Aydin works at Hexopan Lab as its founder")
        tea, new = agent.remember("Aydin likes green tea")
        self.assertTrue(new)
        self.assertEqual(tea["kind"], "preference")
        self.assertEqual(agent.guess_kind("Aydin's sister Leila lives in Berlin."), "person")
        self.assertEqual(agent.guess_kind("Aydin is building a Mac app called Eva."), "project")
        self.assertEqual(agent.guess_kind("Aydin lives in Delft."), "fact")
        _, new = agent.remember("Aydin likes black coffee", "preference")
        self.assertTrue(new)
        self.assertEqual(len(agent.store.rows("SELECT * FROM memory")), 3)

    def test_tools_remember_recall_forget(self):
        box = agent.Toolbox(computer=False)
        self.assertTrue({"remember", "recall", "forget"} <= {t["name"] for t in box.specs()})
        result, activity = box.run(call("remember", {"text": "Aydin's sister Leila lives in Berlin", "kind": "person"}))
        self.assertFalse(activity["failed"])
        result, _ = box.run(call("recall", {"query": "where does Leila live"}))
        self.assertIn("Berlin", result)
        result, activity = box.run(call("forget", {"id": "Leila"}))
        self.assertFalse(activity["failed"])
        result, _ = box.run(call("recall", {"query": "Leila"}))
        self.assertIn("Nothing in your memory", result)

    def test_recall_finds_earlier_conversations_but_not_this_one(self):
        now = agent.iso(agent.utcnow())
        for chat, text in (("old", "My flight to Lisbon leaves on the ninth"), ("this", "what about Lisbon?")):
            agent.store.save("conversation", {"id": chat, "title": chat.title(), "createdAt": now, "updatedAt": now, "pinned": False})
            agent.store.save("message", {"id": chat + "-1", "conversationId": chat, "role": "user", "text": text, "reasoning": "",
                                         "attachments": [], "activity": [], "model": None, "createdAt": now})
        result, _ = agent.Toolbox(computer=False, conversation="this").run(call("recall", {"query": "Lisbon flight"}))
        self.assertIn("leaves on the ninth", result)
        self.assertNotIn("what about", result)

    def test_prompt_carries_what_bears_on_the_question(self):
        agent.remember("Aydin is allergic to peanuts")
        for index in range(20):
            agent.remember(f"Unrelated thing number {index} about gardening tool {index}")
        prompt = agent.system_prompt(agent.store.settings(), True, False, about="can I eat this peanuts snack?")
        self.assertIn("allergic to peanuts", prompt)

    def test_offline_has_no_web_tools(self):
        names = {t["name"] for t in agent.Toolbox(computer=True, web=False).specs()}
        self.assertIn("run_command", names)
        self.assertNotIn("search_web", names)
        result, activity = agent.Toolbox(computer=True, web=False).run(call("search_web", {"query": "news"}))
        self.assertTrue(activity["failed"])
        self.assertIn("offline", agent.system_prompt(agent.store.settings(), True, True, web=False))

    def test_a_promise_to_remember_needs_the_tool(self):
        self.assertTrue(agent.unbacked_claim("I'll remember that you like tea.", set()))
        self.assertFalse(agent.unbacked_claim("I'll remember that you like tea.", {"remember"}))


class DreamTests(unittest.TestCase):
    def setUp(self):
        fresh_store({"userName": "Aydin"})
        self.brain = agent.brain
        agent.brain = lambda value=None: {"model": "m", "dialect": "openai", "base": "/v1", "historyCharacters": 8000}

    def tearDown(self):
        agent.brain = self.brain

    def say(self, role, text, minutes_ago):
        when = agent.iso(agent.utcnow() - dt.timedelta(minutes=minutes_ago))
        if not agent.store.one("SELECT id FROM conversation WHERE id = 'c1'"):
            agent.store.save("conversation", {"id": "c1", "title": "Trip", "createdAt": when, "updatedAt": when, "pinned": False})
        agent.store.save("message", {"id": agent.new_id(), "conversationId": "c1", "role": role, "text": text, "reasoning": "",
                                     "attachments": [], "activity": [], "model": None, "createdAt": when})

    def test_parsers(self):
        self.assertEqual(agent.parse_learned("Here you go:\n- [preference] Aydin prefers short answers.\n2. (person) Leila is his sister.\n- NONE\n* Aydin lives in Delft."),
                         [("preference", "Aydin prefers short answers."), ("person", "Leila is his sister."), ("fact", "Aydin lives in Delft.")])
        self.assertEqual(agent.parse_learned("NONE"), [])
        title, body, ideas = agent.parse_reflection("**TITLE:** A trip takes shape\nJOURNAL: We planned Lisbon.\nIt felt good.\nIDEA: Draft a packing list.\nIDEA: none")
        self.assertEqual((title, body, ideas), ("A trip takes shape", "We planned Lisbon. It felt good.", ["Draft a packing list."]))
        title, body, ideas = agent.parse_reflection("Today was calm and I mostly listened.")
        self.assertEqual((title, ideas), ("Today was calm and I", []))
        self.assertEqual(body, "Today was calm and I mostly listened.")

    def test_waits_for_a_quiet_moment(self):
        settings = agent.store.settings()
        self.assertFalse(agent.dream_ready(agent.utcnow(), settings))
        self.say("user", "I'm flying to Lisbon on the ninth", 2)
        self.assertFalse(agent.dream_ready(agent.utcnow(), settings))
        self.assertTrue(agent.dream_ready(agent.utcnow() + dt.timedelta(seconds=agent.DREAM_IDLE), settings))
        self.assertFalse(agent.dream_ready(agent.utcnow() + dt.timedelta(hours=1), {**settings, "dreams": False}))

    def test_dream_learns_writes_and_does_not_repeat(self):
        self.say("user", "I'm flying to Lisbon on the ninth with my sister Leila", 30)
        self.say("assistant", "Lovely. Want me to plan it?", 29)
        script = Script([
            [("text", "- [plan] Aydin is flying to Lisbon on the ninth.\n- [person] Aydin's sister is called Leila.")],
            [("text", "TITLE: Lisbon with Leila\nJOURNAL: Aydin told me about the trip. I want it to go smoothly.\nIDEA: Draft a packing list for Lisbon.")],
        ])
        entry = agent.dream(model_stream=script)
        self.assertEqual(entry["title"], "Lisbon with Leila")
        self.assertEqual(entry["learned"], 2)
        self.assertEqual(entry["ideas"], [{"text": "Draft a packing list for Lisbon.", "state": "open"}])
        self.assertIn("Aydin: I'm flying to Lisbon", script.requests[0]["turns"][0]["text"])
        self.assertIn("# Trip (20", script.requests[0]["turns"][0]["text"])
        self.assertEqual(script.requests[0]["tools"], [])
        self.assertEqual({m["kind"] for m in agent.store.rows("SELECT * FROM memory")}, {"plan", "person"})
        self.assertEqual(len(agent.store.rows("SELECT * FROM journal")), 1)
        self.assertEqual(agent.store.rows("SELECT title FROM notification")[0]["title"], "Eva had an idea")
        # Nothing new was said: no second dream.
        self.assertIsNone(agent.dream(model_stream=Script([])))
        self.assertFalse(agent.dream_ready(agent.utcnow() + dt.timedelta(hours=1), agent.store.settings()))
        # Her next prompt carries what she learned and wrote.
        prompt = agent.system_prompt(agent.store.settings(), True, False, about="Lisbon")
        self.assertIn("flying to Lisbon", prompt)
        self.assertIn("Your latest journal entry", prompt)

    def test_the_user_speaking_ends_the_dream(self):
        self.say("user", "Remember I prefer trains over planes", 30)

        def interrupted(brain_info, system, turns, tools, cancel):
            agent.dream_cancel.set()
            return iter([("text", "- [preference] Aydin prefers trains.")])

        self.assertIsNone(agent.dream(model_stream=interrupted))
        self.assertEqual(agent.store.rows("SELECT * FROM memory"), [])
        self.assertEqual(agent.store.rows("SELECT * FROM journal"), [])
        self.assertTrue(agent.undreamt())


if __name__ == "__main__":
    unittest.main()
