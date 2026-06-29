// deno-lint-ignore-file require-await
import {
  assertEquals,
  assertRejects,
  assertStringIncludes,
} from "https://deno.land/std@0.224.0/assert/mod.ts";
import { GoogleTasksRestClient } from "./google_tasks_client.ts";
import type { TasksSyncTask } from "./types.ts";

type RecordedRequest = {
  url: string;
  method: string;
  authorization: string | null;
  contentType: string | null;
  body: unknown;
};

function jsonResponse(body: unknown, init: ResponseInit = {}): Response {
  return new Response(JSON.stringify(body), {
    status: init.status ?? 200,
    headers: { "content-type": "application/json", ...init.headers },
  });
}

function parseBody(init?: RequestInit): unknown {
  return typeof init?.body === "string" ? JSON.parse(init.body) : undefined;
}

const task: TasksSyncTask = {
  id: "task-1",
  title: "Call supplier",
  notes: "Ask about delivery",
  dueDate: "2026-05-20",
  googleTaskListId: "list/with spaces",
};

Deno.test("importTasks lists task lists and tasks, preserves source list ids, and maps fields", async () => {
  const requests: RecordedRequest[] = [];
  const client = new GoogleTasksRestClient({
    accessTokenProvider: {
      accessTokenFor: async (userId) => {
        assertEquals(userId, "user-1");
        return "access-token-1";
      },
    },
    fetch: async (input, init) => {
      const url = String(input);
      requests.push({
        url,
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        contentType: new Headers(init?.headers).get("content-type"),
        body: parseBody(init),
      });

      if (url === "https://tasks.googleapis.com/tasks/v1/users/@me/lists") {
        return jsonResponse({
          items: [
            { id: "primary" },
            { id: "list/with spaces" },
            { title: "missing id" },
          ],
        });
      }

      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&dueMin=2026-05-01&dueMax=2026-05-31"
      ) {
        return jsonResponse({
          items: [{
            id: "google-task-1",
            title: "Imported task",
            notes: "From Google",
            due: "2026-05-20T00:00:00.000Z",
            status: "needsAction",
            updated: "2026-05-19T10:01:00.000Z",
          }, {
            id: "google-task-2",
            title: "",
            status: "completed",
            completed: "2026-05-21T12:00:00.000Z",
            hidden: true,
            updated: "2026-05-21T12:01:00.000Z",
          }, {
            id: "google-task-deleted",
            status: "completed",
            deleted: true,
            updated: "2026-05-22T12:00:00.000Z",
          }],
        });
      }

      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/lists/list%2Fwith%20spaces/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&dueMin=2026-05-01&dueMax=2026-05-31"
      ) {
        return jsonResponse({
          items: [{
            id: "google-task-3",
            title: "Second list",
            due: "2026-05-22T05:00:00.000Z",
            status: "needsAction",
          }],
        });
      }

      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importTasks({ userId: "user-1" }, {
    operation: "import",
    dueMin: "2026-05-01",
    dueMax: "2026-05-31",
  });

  assertEquals(
    requests.map((request) => request.authorization),
    ["Bearer access-token-1", "Bearer access-token-1", "Bearer access-token-1"],
  );
  assertEquals(
    requests.map((request) => request.url),
    [
      "https://tasks.googleapis.com/tasks/v1/users/@me/lists",
      "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&dueMin=2026-05-01&dueMax=2026-05-31",
      "https://tasks.googleapis.com/tasks/v1/lists/list%2Fwith%20spaces/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&dueMin=2026-05-01&dueMax=2026-05-31",
    ],
  );
  assertEquals(result, [
    {
      googleTaskListId: "primary",
      googleTaskId: "google-task-1",
      title: "Imported task",
      notes: "From Google",
      dueDate: "2026-05-20",
      status: "needsAction",
      updated: "2026-05-19T10:01:00.000Z",
    },
    {
      googleTaskListId: "primary",
      googleTaskId: "google-task-2",
      title: "",
      status: "completed",
      completed: "2026-05-21T12:00:00.000Z",
      hidden: true,
      updated: "2026-05-21T12:01:00.000Z",
    },
    {
      googleTaskListId: "primary",
      googleTaskId: "google-task-deleted",
      title: "",
      status: "completed",
      deleted: true,
      updated: "2026-05-22T12:00:00.000Z",
    },
    {
      googleTaskListId: "list/with spaces",
      googleTaskId: "google-task-3",
      title: "Second list",
      dueDate: "2026-05-22",
      status: "needsAction",
    },
  ]);
});

Deno.test("create update and delete use Google Tasks HTTP contract", async () => {
  const requests: RecordedRequest[] = [];
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input, init) => {
      requests.push({
        url: String(input),
        method: init?.method ?? "GET",
        authorization: new Headers(init?.headers).get("authorization"),
        contentType: new Headers(init?.headers).get("content-type"),
        body: parseBody(init),
      });

      if (init?.method === "DELETE") {
        return new Response(null, { status: 204 });
      }
      return jsonResponse({
        id: init?.method === "POST" ? "created-task" : "updated-task",
        updated: "2026-05-19T10:01:00.000Z",
      });
    },
  });

  const createResult = await client.createTask(task, { userId: "user-1" });
  const updateResult = await client.updateTask({
    ...task,
    googleTaskId: "task/with spaces",
    status: "completed",
    completed: "2026-05-21T12:00:00.000Z",
  }, { userId: "user-1" });
  await client.deleteTask({
    ...task,
    googleTaskId: "task/with spaces",
  }, { userId: "user-1" });

  assertEquals(createResult, {
    id: "created-task",
    updated: "2026-05-19T10:01:00.000Z",
  });
  assertEquals(updateResult, {
    id: "updated-task",
    updated: "2026-05-19T10:01:00.000Z",
  });
  assertEquals(requests, [
    {
      url:
        "https://tasks.googleapis.com/tasks/v1/lists/list%2Fwith%20spaces/tasks",
      method: "POST",
      authorization: "Bearer access-token-1",
      contentType: "application/json",
      body: {
        title: "Call supplier",
        notes: "Ask about delivery",
        due: "2026-05-20T00:00:00.000Z",
      },
    },
    {
      url:
        "https://tasks.googleapis.com/tasks/v1/lists/list%2Fwith%20spaces/tasks/task%2Fwith%20spaces",
      method: "PATCH",
      authorization: "Bearer access-token-1",
      contentType: "application/json",
      body: {
        title: "Call supplier",
        notes: "Ask about delivery",
        due: "2026-05-20T00:00:00.000Z",
        status: "completed",
        completed: "2026-05-21T12:00:00.000Z",
      },
    },
    {
      url:
        "https://tasks.googleapis.com/tasks/v1/lists/list%2Fwith%20spaces/tasks/task%2Fwith%20spaces",
      method: "DELETE",
      authorization: "Bearer access-token-1",
      contentType: null,
      body: undefined,
    },
  ]);
});

Deno.test("explicit null notes clears Google task notes", async () => {
  const bodies: unknown[] = [];
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (_input, init) => {
      bodies.push(parseBody(init));
      return jsonResponse({
        id: "updated-task",
        updated: "2026-05-19T10:01:00.000Z",
      });
    },
  });

  await client.updateTask({
    ...task,
    googleTaskId: "google-task-1",
    notes: null,
  }, { userId: "user-1" });

  assertEquals(bodies, [{
    title: "Call supplier",
    notes: "",
    due: "2026-05-20T00:00:00.000Z",
  }]);
});

Deno.test("update and delete require googleTaskId", async () => {
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => jsonResponse({}),
  });

  await assertRejects(
    () => client.updateTask(task, { userId: "user-1" }),
    Error,
    "googleTaskId is required for update",
  );
  await assertRejects(
    () => client.deleteTask(task, { userId: "user-1" }),
    Error,
    "googleTaskId is required for delete",
  );
});

Deno.test("create and update require nonblank Google response task ids", async () => {
  for (
    const [operation, responseBody] of [
      ["create missing id", { updated: "2026-05-19T10:01:00.000Z" }],
      ["create blank id", { id: " ", updated: "2026-05-19T10:01:00.000Z" }],
      ["update missing id", { updated: "2026-05-19T10:01:00.000Z" }],
      ["update blank id", { id: " ", updated: "2026-05-19T10:01:00.000Z" }],
    ] as const
  ) {
    const client = new GoogleTasksRestClient({
      accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
      fetch: async () => jsonResponse(responseBody),
    });

    await assertRejects(
      () =>
        operation.startsWith("create")
          ? client.createTask(task, { userId: "user-1" })
          : client.updateTask({
            ...task,
            googleTaskId: "google-task-1",
          }, { userId: "user-1" }),
      Error,
      "Google Tasks response missing task id",
    );
  }
});

Deno.test("delete treats not found Google tasks as success", async () => {
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => new Response("not found", { status: 404 }),
  });

  await client.deleteTask({
    ...task,
    googleTaskId: "google-task-1",
  }, { userId: "user-1" });
});

Deno.test("non-ok Google Tasks responses throw useful text", async () => {
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async () => new Response("quota denied", { status: 403 }),
  });

  const error = await assertRejects(
    () => client.createTask(task, { userId: "user-1" }),
    Error,
  );
  assertStringIncludes(
    error.message,
    "Google Tasks API create failed (403): quota denied",
  );
});

Deno.test("importTasks follows task list and task pagination", async () => {
  const requests: string[] = [];
  const client = new GoogleTasksRestClient({
    accessTokenProvider: { accessTokenFor: async () => "access-token-1" },
    fetch: async (input) => {
      const url = String(input);
      requests.push(url);

      if (url === "https://tasks.googleapis.com/tasks/v1/users/@me/lists") {
        return jsonResponse({
          items: [{ id: "primary" }],
          nextPageToken: "lists-page-2",
        });
      }
      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/users/@me/lists?pageToken=lists-page-2"
      ) {
        return jsonResponse({ items: [{ id: "second" }] });
      }
      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true"
      ) {
        return jsonResponse({
          items: [{ id: "primary-task-1", title: "First page" }],
          nextPageToken: "tasks-page-2",
        });
      }
      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&pageToken=tasks-page-2"
      ) {
        return jsonResponse({
          items: [{ id: "primary-task-2", title: "Second page" }],
        });
      }
      if (
        url ===
          "https://tasks.googleapis.com/tasks/v1/lists/second/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true"
      ) {
        return jsonResponse({
          items: [{ id: "second-task-1", title: "Second list" }],
        });
      }

      throw new Error(`Unexpected request: ${url}`);
    },
  });

  const result = await client.importTasks({ userId: "user-1" });

  assertEquals(requests, [
    "https://tasks.googleapis.com/tasks/v1/users/@me/lists",
    "https://tasks.googleapis.com/tasks/v1/users/@me/lists?pageToken=lists-page-2",
    "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true",
    "https://tasks.googleapis.com/tasks/v1/lists/primary/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true&pageToken=tasks-page-2",
    "https://tasks.googleapis.com/tasks/v1/lists/second/tasks?showCompleted=true&showHidden=true&showDeleted=true&showAssigned=true",
  ]);
  assertEquals(
    result.map((importedTask) => importedTask.googleTaskId),
    ["primary-task-1", "primary-task-2", "second-task-1"],
  );
});
