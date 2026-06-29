// deno-lint-ignore-file require-await
import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handleTasksSync, handleTasksSyncHttpRequest } from "./index.ts";
import type { GoogleTasksClient } from "./google_tasks_client.ts";
import type {
  ImportedGoogleTask,
  TasksSyncContext,
  TasksSyncRequest,
  TasksSyncTask,
} from "./types.ts";

const baseTask: TasksSyncTask = {
  id: "task-1",
  title: "Call supplier",
  notes: "Ask about delivery",
  dueDate: "2026-05-20",
  googleTaskListId: "list-1",
};

const syncContext: TasksSyncContext = { userId: "user-1" };

// Unit tests use unsigned JWT-shaped tokens because Supabase verifies the
// Authorization JWT before this handler runs in deployed Edge Functions.
function supabaseVerifiedAuthorizationHeader(userId = "user-1"): string {
  const encode = (value: unknown) =>
    btoa(JSON.stringify(value))
      .replaceAll("=", "")
      .replaceAll("+", "-")
      .replaceAll("/", "_");
  return `Bearer ${encode({ alg: "none" })}.${encode({ sub: userId })}.`;
}

function validTwoPartAuthorizationHeader(userId = "user-1"): string {
  return supabaseVerifiedAuthorizationHeader(userId).slice(0, -1);
}

function recordingGoogleClient(calls: string[]): GoogleTasksClient {
  return {
    importTasks: async () => {
      calls.push("import");
      return [];
    },
    createTask: async () => {
      calls.push("create");
      return { id: "unused", updated: "unused" };
    },
    updateTask: async () => {
      calls.push("update");
      return { id: "unused", updated: "unused" };
    },
    deleteTask: async () => {
      calls.push("delete");
    },
  };
}

Deno.test("import returns Google Tasks for authenticated context", async () => {
  const contexts: TasksSyncContext[] = [];
  const importedTasks: ImportedGoogleTask[] = [{
    googleTaskListId: "list-1",
    googleTaskId: "google-task-1",
    title: "Imported task",
    notes: "From Google",
    dueDate: "2026-05-20",
    status: "needsAction",
  }];

  const response = await handleTasksSync(
    { operation: "import", dueMin: "2026-05-01", dueMax: "2026-05-31" },
    {
      importTasks: async (context, request) => {
        contexts.push(context);
        assertEquals(request, {
          operation: "import",
          dueMin: "2026-05-01",
          dueMax: "2026-05-31",
        });
        return importedTasks;
      },
      createTask: async () => ({ id: "unused", updated: "unused" }),
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async () => undefined,
    },
    syncContext,
  );

  assertEquals(contexts, [syncContext]);
  assertEquals(response, {
    ok: true,
    tasks: importedTasks,
  });
});

Deno.test("create writes to Google and returns task mapping", async () => {
  const createCalls: TasksSyncTask[] = [];

  const response = await handleTasksSync(
    { operation: "create", task: baseTask },
    {
      importTasks: async () => [],
      createTask: async (task) => {
        createCalls.push(task);
        return {
          id: "google-created-1",
          updated: "2026-05-19T10:01:00.000Z",
        };
      },
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async () => undefined,
    },
    syncContext,
  );

  assertEquals(createCalls, [baseTask]);
  assertEquals(response, {
    ok: true,
    googleTaskId: "google-created-1",
    updated: "2026-05-19T10:01:00.000Z",
  });
});

Deno.test("update and complete route through updateTask", async () => {
  for (const operation of ["update", "complete"] as const) {
    const updateCalls: TasksSyncTask[] = [];
    const task = {
      ...baseTask,
      googleTaskId: `google-${operation}-1`,
      status: operation === "complete" ? "completed" : "needsAction",
    } as const;

    const response = await handleTasksSync(
      { operation, task },
      {
        importTasks: async () => [],
        createTask: async () => ({ id: "unused", updated: "unused" }),
        updateTask: async (updatedTask) => {
          updateCalls.push(updatedTask);
          return {
            id: `google-${operation}-updated`,
            updated: "2026-05-19T10:02:00.000Z",
          };
        },
        deleteTask: async () => undefined,
      },
      syncContext,
    );

    assertEquals(updateCalls, [task]);
    assertEquals(response, {
      ok: true,
      googleTaskId: `google-${operation}-updated`,
      updated: "2026-05-19T10:02:00.000Z",
    });
  }
});

Deno.test("delete requires google task id before calling Google", async () => {
  const calls: string[] = [];

  const response = await handleTasksSync(
    { operation: "delete", task: baseTask },
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "googleTaskId is required for delete",
  });
});

Deno.test("delete calls Google and returns the existing google task id", async () => {
  const deleteCalls: TasksSyncTask[] = [];
  const task = { ...baseTask, googleTaskId: "google-existing-1" };

  const response = await handleTasksSync(
    { operation: "delete", task },
    {
      importTasks: async () => [],
      createTask: async () => ({ id: "unused", updated: "unused" }),
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async (deletedTask) => {
        deleteCalls.push(deletedTask);
      },
    },
    syncContext,
  );

  assertEquals(deleteCalls, [task]);
  assertEquals(response, {
    ok: true,
    googleTaskId: "google-existing-1",
  });
});

Deno.test("missing or invalid task shape returns controlled error", async () => {
  for (
    const request of [
      { operation: "create" },
      { operation: "create", task: null },
      { operation: "create", task: { ...baseTask, title: 7 } },
      { operation: "create", task: { ...baseTask, googleTaskListId: "" } },
      { operation: "create", task: { ...baseTask, status: "archived" } },
      { operation: "create", task: { ...baseTask, completed: 7 } },
    ] as unknown as TasksSyncRequest[]
  ) {
    const calls: string[] = [];

    const response = await handleTasksSync(
      request,
      recordingGoogleClient(calls),
      syncContext,
    );

    assertEquals(calls, []);
    assertEquals(response.ok, false);
  }
});

Deno.test("update and complete require google task id before calling Google", async () => {
  for (const operation of ["update", "complete"] as const) {
    const calls: string[] = [];

    const response = await handleTasksSync(
      { operation, task: { ...baseTask, googleTaskId: " " } },
      recordingGoogleClient(calls),
      syncContext,
    );

    assertEquals(calls, []);
    assertEquals(response, {
      ok: false,
      errorMessage: `googleTaskId is required for ${operation}`,
    });
  }
});

Deno.test("unsupported operation returns controlled error and does not call Google", async () => {
  const calls: string[] = [];

  const response = await handleTasksSync(
    { operation: "archive", task: baseTask } as unknown as TasksSyncRequest,
    recordingGoogleClient(calls),
    syncContext,
  );

  assertEquals(calls, []);
  assertEquals(response, {
    ok: false,
    errorMessage: "Unsupported tasks operation",
  });
});

Deno.test("thrown Error and non-Error values return controlled error responses", async () => {
  const errorResponse = await handleTasksSync(
    { operation: "create", task: baseTask },
    {
      importTasks: async () => [],
      createTask: async () => {
        throw new Error("Google quota exceeded");
      },
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async () => undefined,
    },
    syncContext,
  );
  assertEquals(errorResponse, {
    ok: false,
    errorMessage: "Google quota exceeded",
  });

  const nonErrorResponse = await handleTasksSync(
    { operation: "create", task: baseTask },
    {
      importTasks: async () => [],
      createTask: async () => {
        throw "Google quota exceeded";
      },
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async () => undefined,
    },
    syncContext,
  );
  assertEquals(nonErrorResponse, {
    ok: false,
    errorMessage: "Tasks sync failed",
  });
});

Deno.test("http handler accepts CORS preflight", async () => {
  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync", { method: "OPTIONS" }),
  );

  assertEquals(response.status, 204);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(
    response.headers.get("access-control-allow-methods"),
    "POST, OPTIONS",
  );
});

Deno.test("http handler rejects non-post requests", async () => {
  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync"),
  );

  assertEquals(response.status, 405);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "POST required",
  });
});

Deno.test("http handler requires an authenticated user", async () => {
  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync", {
      method: "POST",
      body: JSON.stringify({ operation: "create", task: baseTask }),
    }),
  );

  assertEquals(response.status, 401);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "Authenticated user is required",
  });
});

Deno.test("http handler rejects malformed bearer tokens", async () => {
  for (
    const authorization of [
      validTwoPartAuthorizationHeader("two-part-user"),
      "Bearer header.payload",
      "Bearer header.not-base64.signature",
      supabaseVerifiedAuthorizationHeader(" "),
      "bearer header.payload.signature",
    ]
  ) {
    const response = await handleTasksSyncHttpRequest(
      new Request("http://localhost/tasks-sync", {
        method: "POST",
        headers: { authorization },
        body: JSON.stringify({ operation: "create", task: baseTask }),
      }),
    );

    assertEquals(response.status, 401);
    assertEquals(response.headers.get("access-control-allow-origin"), "*");
    assertEquals(await response.json(), {
      ok: false,
      errorMessage: "Authenticated user is required",
    });
  }
});

Deno.test("http handler rejects invalid json bodies", async () => {
  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync", {
      method: "POST",
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: "{",
    }),
  );

  assertEquals(response.status, 400);
  assertEquals(await response.json(), {
    ok: false,
    errorMessage: "Invalid JSON body",
  });
});

Deno.test("http handler invokes the sync contract", async () => {
  const contexts: TasksSyncContext[] = [];

  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync", {
      method: "POST",
      headers: {
        authorization: supabaseVerifiedAuthorizationHeader("user-http"),
      },
      body: JSON.stringify({ operation: "create", task: baseTask }),
    }),
    {
      importTasks: async () => [],
      createTask: async (_task, context) => {
        contexts.push(context);
        return {
          id: "google-created-1",
          updated: "2026-05-19T10:01:00.000Z",
        };
      },
      updateTask: async () => ({ id: "unused", updated: "unused" }),
      deleteTask: async () => undefined,
    },
  );

  assertEquals(response.status, 200);
  assertEquals(contexts, [{ userId: "user-http" }]);
  assertEquals(await response.json(), {
    ok: true,
    googleTaskId: "google-created-1",
    updated: "2026-05-19T10:01:00.000Z",
  });
});

Deno.test("http handler default client returns controlled reconnect error", async () => {
  const response = await handleTasksSyncHttpRequest(
    new Request("http://localhost/tasks-sync", {
      method: "POST",
      headers: { authorization: supabaseVerifiedAuthorizationHeader() },
      body: JSON.stringify({ operation: "import" }),
    }),
  );

  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    ok: false,
    errorMessage:
      "Google Calendar connection unavailable; reconnect Google Calendar",
  });
});
