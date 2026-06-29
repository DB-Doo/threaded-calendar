import {
  type GoogleTasksClient,
  GoogleTasksRestClient,
} from "./google_tasks_client.ts";
import {
  contextFromAuthorization,
  corsHeaders,
  jsonResponse,
} from "../_shared/auth.ts";
import {
  googleCalendarAccessTokenProvider,
  googleCalendarReconnectError,
} from "../_shared/google_tokens.ts";
import type {
  TasksImportRequest,
  TasksSyncContext,
  TasksSyncRequest,
  TasksSyncResponse,
  TasksSyncTask,
} from "./types.ts";

export async function handleTasksSync(
  request: TasksSyncRequest,
  google: GoogleTasksClient,
  context: TasksSyncContext,
): Promise<TasksSyncResponse> {
  try {
    const validationError = validateRequest(request);
    if (validationError != null) {
      return { ok: false, errorMessage: validationError };
    }

    switch (request.operation) {
      case "import": {
        const tasks = await google.importTasks(context, request);
        return { ok: true, tasks };
      }
      case "create": {
        const result = await google.createTask(request.task, context);
        return { ok: true, googleTaskId: result.id, updated: result.updated };
      }
      case "update":
      case "complete": {
        if (!request.task.googleTaskId?.trim()) {
          return {
            ok: false,
            errorMessage: `googleTaskId is required for ${request.operation}`,
          };
        }
        const result = await google.updateTask(request.task, context);
        return { ok: true, googleTaskId: result.id, updated: result.updated };
      }
      case "delete": {
        if (!request.task.googleTaskId?.trim()) {
          return {
            ok: false,
            errorMessage: "googleTaskId is required for delete",
          };
        }
        await google.deleteTask(request.task, context);
        return { ok: true, googleTaskId: request.task.googleTaskId };
      }
      default:
        return {
          ok: false,
          errorMessage: "Unsupported tasks operation",
        };
    }
  } catch (error) {
    return {
      ok: false,
      errorMessage: error instanceof Error
        ? tasksSyncErrorMessage(error)
        : "Tasks sync failed",
    };
  }
}

export async function handleTasksSyncHttpRequest(
  request: Request,
  google: GoogleTasksClient = defaultGoogleTasksClient,
): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ ok: false, errorMessage: "POST required" }, {
      status: 405,
    });
  }

  const context = contextFromAuthorization(
    request.headers.get("authorization"),
  );
  if (context == null) {
    return jsonResponse(
      { ok: false, errorMessage: "Authenticated user is required" },
      { status: 401 },
    );
  }

  let body: TasksSyncRequest;
  try {
    body = await request.json();
  } catch (_) {
    return jsonResponse({ ok: false, errorMessage: "Invalid JSON body" }, {
      status: 400,
    });
  }

  return jsonResponse(await handleTasksSync(body, google, context));
}

function validateRequest(request: TasksSyncRequest): string | null {
  if (request == null || typeof request !== "object") {
    return "Unsupported tasks operation";
  }

  if (
    request.operation !== "create" &&
    request.operation !== "update" &&
    request.operation !== "complete" &&
    request.operation !== "delete" &&
    request.operation !== "import"
  ) {
    return "Unsupported tasks operation";
  }

  if (request.operation === "import") {
    return validateImportRequest(request);
  }

  if (!isTasksSyncTask(request.task)) {
    return "Tasks sync task is required";
  }

  for (const field of ["id", "title", "googleTaskListId"] as const) {
    if (!request.task[field].trim()) {
      return `${field} is required`;
    }
  }

  return null;
}

function validateImportRequest(request: TasksImportRequest): string | null {
  if (request.dueMin != null && typeof request.dueMin !== "string") {
    return "dueMin must be a string";
  }
  if (request.dueMax != null && typeof request.dueMax !== "string") {
    return "dueMax must be a string";
  }
  return null;
}

function isTasksSyncTask(value: unknown): value is TasksSyncTask {
  if (value == null || typeof value !== "object") {
    return false;
  }

  const task = value as Partial<Record<keyof TasksSyncTask, unknown>>;
  return typeof task.id === "string" &&
    typeof task.title === "string" &&
    typeof task.googleTaskListId === "string" &&
    (task.googleTaskId == null || typeof task.googleTaskId === "string") &&
    (task.notes == null || typeof task.notes === "string") &&
    (task.dueDate == null || typeof task.dueDate === "string") &&
    (task.status == null || task.status === "needsAction" ||
      task.status === "completed") &&
    (task.completed == null || typeof task.completed === "string");
}

function tasksSyncErrorMessage(error: Error): string {
  if (error.message === googleCalendarReconnectError) {
    return "Google Tasks connection unavailable; reconnect Google";
  }
  return error.message;
}

const defaultGoogleTasksClient: GoogleTasksClient = new GoogleTasksRestClient({
  accessTokenProvider: googleCalendarAccessTokenProvider(),
});

if (import.meta.main) {
  Deno.serve((request) => handleTasksSyncHttpRequest(request));
}
