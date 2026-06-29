export type TasksOperation =
  | "import"
  | "create"
  | "update"
  | "complete"
  | "delete";
export type TasksWriteOperation = Exclude<TasksOperation, "import">;

export type TasksSyncContext = {
  userId: string;
};

export type TasksSyncTask = {
  id: string;
  title: string;
  notes?: string | null;
  dueDate?: string;
  googleTaskListId: string;
  googleTaskId?: string;
  status?: "needsAction" | "completed";
  completed?: string;
};

export type ImportedGoogleTask = {
  googleTaskListId: string;
  googleTaskId: string;
  title: string;
  notes?: string;
  dueDate?: string;
  status: "needsAction" | "completed";
  completed?: string;
  hidden?: boolean;
  deleted?: boolean;
  updated?: string;
};

export type TasksImportRequest = {
  operation: "import";
  dueMin?: string;
  dueMax?: string;
};

export type TasksWriteRequest = {
  operation: TasksWriteOperation;
  task: TasksSyncTask;
};

export type TasksSyncRequest = TasksImportRequest | TasksWriteRequest;

export type TasksSyncResponse = {
  ok: boolean;
  googleTaskId?: string;
  updated?: string;
  tasks?: ImportedGoogleTask[];
  errorMessage?: string;
};
