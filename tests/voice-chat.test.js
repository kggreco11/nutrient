import test from "node:test";
import assert from "node:assert/strict";
import { runAgent } from "../server/agent.js";

const database = [
  { id: "rice", name: "Jasmine rice", serving: "100 g", calories: 130 },
  { id: "egg", name: "Egg", serving: "1 egg", calories: 70 },
];
function call(name, args, id) {
  return { id, type: "function", function: { name, arguments: JSON.stringify(args) } };
}

async function chat(messages, replies) {
  let index = 0;
  const result = await runAgent({
    messages,
    database: structuredClone(database),
    apiKey: "test-only",
    fetchImpl: async (_, options) => {
      const history = JSON.parse(options.body).messages;
      assert.deepEqual(
        history.filter((m) => ["user", "assistant"].includes(m.role) && !m.tool_calls),
        messages,
      );
      const message = replies[index++];
      if (message instanceof Error) throw message;
      assert.ok(message, "Unexpected model request");
      return Response.json({ choices: [{ message }] });
    },
  });
  assert.equal(index, replies.length);
  return result;
}

test("clarification and retry preserve one follow-up and one review proposal", async () => {
  const messages = [
    { role: "user", content: "Repeat my meal with half the rice." },
  ];
  const first = await chat(messages, [
    { role: "assistant", content: "Soup or two eggs with 200 g jasmine rice?" },
  ]);
  assert.equal(first.proposal, null);
  messages.push(
    { role: "assistant", content: first.reply },
    { role: "user", content: "The second one. Two eggs, actually three." },
  );
  const original = structuredClone(messages);
  const lookup = {
    role: "assistant",
    tool_calls: [
      call("search_food_database", { query: "jasmine rice" }, "1"),
      call("search_food_database", { query: "egg" }, "2"),
    ],
  };
  const propose = {
    role: "assistant",
    tool_calls: [
      call("propose_meal", {
        components: [
          { foodId: "rice", quantity: 1 },
          { foodId: "egg", quantity: 3 },
        ],
      }, "3"),
    ],
  };
  await assert.rejects(chat(messages, [lookup, Error("interrupted reply")]), /interrupted reply/);
  const retry = await chat(messages, [lookup, propose]);
  assert.deepEqual(messages, original);
  assert.deepEqual(retry.proposal, [
    { food: database[0], quantity: 1 },
    { food: database[1], quantity: 3 },
  ]);
});
