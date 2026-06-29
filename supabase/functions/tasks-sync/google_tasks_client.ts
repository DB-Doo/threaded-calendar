import type {
  ImportedGoogleTask,
  TasksImportRequest,
  TasksSyncContext,
  TasksSyncTask,
} from "./types.ts";

export type GoogleTasksWriteResult = {
  id: string;
  updated?: string;
};

export type GoogleTasksClient = {
  importTasks(
    context: TasksSyncContext,
    request?: TasksImportRequest,
  ): Promise<ImportedGoogleTask[]>;
  createTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTasksWriteResult>;
  updateTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTasksWriteResult>;
  deleteTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<void>;
};

export type AccessTokenProvider = {
  accessTokenFor(userId: string): Promise<string>;
};

type FetchLike = typeof fetch;

type GoogleTasksRestClientOptions = {
  accessTokenProvider: AccessTokenProvider;
  fetch?: FetchLike;
};

type GoogleTaskListsResponse = {
  items?: Array<{ id?: string }>;
  nextPageToken?: string;
};

type GoogleTask = {
  id?: string;
  title?: string;
  notes?: string;
  due?: string;
  status?: string;
  completed?: string;
  hidden?: boolean;
  deleted?: boolean;
  updated?: string;
};

type GoogleTasksResponse = {
  items?: GoogleTask[];
  nextPageToken?: string;
};

type GoogleWriteResponse = {
  id?: string;
  updated?: string;
};

const googleTasksBaseUrl = "https://tasks.googleapis.com/tasks/v1";

export class GoogleTasksRestClient implements GoogleTasksClient {
  readonly #accessTokenProvider: AccessTokenProvider;
  readonly #fetch: FetchLike;

  constructor(options: GoogleTasksRestClientOptions) {
    this.#accessTokenProvider = options.accessTokenProvider;
    this.#fetch = options.fetch ?? fetch;
  }

  async importTasks(
    context: TasksSyncContext,
    request?: TasksImportRequest,
  ): Promise<ImportedGoogleTask[]> {
    const taskListIds = await this.#taskListIds(context);
    const tasks: ImportedGoogleTask[] = [];

    for (const taskListId of taskListIds) {
      tasks.push(...await this.#tasksForList(context, taskListId, request));
    }

    return tasks;
  }

  async createTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTasksWriteResult> {
    const response = await this.#request(
      context,
      `${googleTasksBaseUrl}/lists/${
        encodeURIComponent(task.googleTaskListId)
      }/tasks`,
      {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(toGoogleTaskBody(task)),
      },
      "create",
    );
    const body = await response.json() as GoogleWriteResponse;
    return writeResultFromResponse(body);
  }

  async updateTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<GoogleTasksWriteResult> {
    const googleTaskId = requiredGoogleTaskId(task, "update");
    const response = await this.#request(
      context,
      `${googleTasksBaseUrl}/lists/${
        encodeURIComponent(task.googleTaskListId)
      }/tasks/${encodeURIComponent(googleTaskId)}`,
      {
        method: "PATCH",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(toGoogleTaskBody(task)),
      },
      "update",
    );
    const body = await response.json() as GoogleWriteResponse;
    return writeResultFromResponse(body);
  }

  async deleteTask(
    task: TasksSyncTask,
    context: TasksSyncContext,
  ): Promise<void> {
    const googleTaskId = requiredGoogleTaskId(task, "delete");
    await this.#request(
      context,
      `${googleTasksBaseUrl}/lists/${
        encodeURIComponent(task.googleTaskListId)
      }/tasks/${encodeURIComponent(googleTaskId)}`,
      { method: "DELETE" },
      "delete",
      { acceptedStatuses: [404] },
    );
  }

  async #taskListIds(context: TasksSyncContext): Promise<string[]> {
    const taskListIds: string[] = [];
    const url = new URL(`${googleTasksBaseUrl}/users/@me/lists`);

    while (true) {
      const response = await this.#request(
        context,
        url.toString(),
        { method: "GET" },
        "task list",
      );
      const body = await response.json() as GoogleTaskListsResponse;
      taskListIds.push(
        ...(body.items ?? [])
          .map((taskList) => taskList.id)
          .filter((taskListId): taskListId is string =>
            typeof taskListId === "string" && taskListId.trim().length > 0
          ),
      );

      const nextPageToken = body.nextPageToken?.trim();
      if (!nextPageToken) {
        break;
      }
      url.searchParams.set("pageToken", nextPageToken);
    }

    return taskListIds;
  }

  async #tasksForList(
    context: TasksSyncContext,
    taskListId: string,
    request?: TasksImportRequest,
  ): Promise<ImportedGoogleTask[]> {
    const url = new URL(
      `${googleTasksBaseUrl}/lists/${encodeURIComponent(taskListId)}/tasks`,
    );
    url.searchParams.set("showCompleted", "true");
    url.searchParams.set("showHidden", "true");
    url.searchParams.set("showDeleted", "true");
    url.searchParams.set("showAssigned", "true");
    if (request?.dueMin?.trim()) {
      url.searchParams.set("dueMin", request.dueMin);
    }
    if (request?.dueMax?.trim()) {
      url.searchParams.set("dueMax", request.dueMax);
    }

    const tasks: ImportedGoogleTask[] = [];
    while (true) {
      const response = await this.#request(
        context,
        url.toString(),
        { method: "GET" },
        "task import",
      );
      const body = await response.json() as GoogleTasksResponse;
      for (const googleTask of body.items ?? []) {
        const mapped = toImportedTask(taskListId, googleTask);
        if (mapped != null) {
          tasks.push(mapped);
        }
      }

      const nextPageToken = body.nextPageToken?.trim();
      if (!nextPageToken) {
        break;
      }
      url.searchParams.set("pageToken", nextPageToken);
    }

    return tasks;
  }

  async #request(
    context: TasksSyncContext,
    url: string,
    init: RequestInit,
    operation: string,
    options: { acceptedStatuses?: number[] } = {},
  ): Promise<Response> {
    const accessToken = await this.#accessTokenProvider.accessTokenFor(
      context.userId,
    );
    const headers = new Headers(init.headers);
    headers.set("authorization", `Bearer ${accessToken}`);

    const response = await this.#fetch(url, { ...init, headers });
    if (options.acceptedStatuses?.includes(response.status)) {
      return response;
    }
    if (!response.ok) {
      const body = await response.text();
      throw new Error(
        `Google Tasks API ${operation} failed (${response.status}): ${
          body || response.statusText
        }`,
      );
    }
    return response;
  }
}

function toGoogleTaskBody(task: TasksSyncTask): unknown {
  const body: {
    title: string;
    notes?: string;
    due?: string;
    status?: "needsAction" | "completed";
    completed?: string;
  } = {
    title: task.title,
  };

  if (Object.hasOwn(task, "notes")) {
    body.notes = task.notes == null ? "" : task.notes;
  }
  if (task.dueDate?.trim()) {
    body.due = `${task.dueDate}T00:00:00.000Z`;
  }
  if (task.status != null) {
    body.status = task.status;
  }
  if (task.completed?.trim()) {
    body.completed = task.completed;
  }

  return body;
}

function writeResultFromResponse(
  body: GoogleWriteResponse,
): GoogleTasksWriteResult {
  if (typeof body.id !== "string" || !body.id.trim()) {
    throw new Error("Google Tasks response missing task id");
  }
  return {
    id: body.id,
    updated: typeof body.updated === "string" ? body.updated : undefined,
  };
}

function requiredGoogleTaskId(task: TasksSyncTask, operation: string): string {
  const googleTaskId = task.googleTaskId?.trim();
  if (!googleTaskId) {
    throw new Error(`googleTaskId is required for ${operation}`);
  }
  return googleTaskId;
}

function toImportedTask(
  googleTaskListId: string,
  googleTask: GoogleTask,
): ImportedGoogleTask | null {
  if (typeof googleTask.id !== "string" || !googleTask.id.trim()) {
    return null;
  }

  const status = googleTask.status === "completed"
    ? "completed"
    : "needsAction";
  const importedTask: ImportedGoogleTask = {
    googleTaskListId,
    googleTaskId: googleTask.id,
    title: typeof googleTask.title === "string" ? googleTask.title : "",
    status,
  };
  if (typeof googleTask.notes === "string") {
    importedTask.notes = googleTask.notes;
  }
  if (typeof googleTask.due === "string" && googleTask.due.length >= 10) {
    importedTask.dueDate = googleTask.due.slice(0, 10);
  }
  if (typeof googleTask.completed === "string") {
    importedTask.completed = googleTask.completed;
  }
  if (typeof googleTask.hidden === "boolean") {
    importedTask.hidden = googleTask.hidden;
  }
  if (typeof googleTask.deleted === "boolean") {
    importedTask.deleted = googleTask.deleted;
  }
  if (typeof googleTask.updated === "string") {
    importedTask.updated = googleTask.updated;
  }

  return importedTask;
}
