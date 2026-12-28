# OllamaKit

**OllamaKit** is a collection of Lazarus / Free Pascal components for building desktop applications around [Ollama](https://ollama.com) - a local and remote large language model (LLM) server.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT)
[![Build with: Lazarus](https://img.shields.io/badge/Build_with-Lazarus-blueviolet)](https://www.lazarus-ide.org/)
[![Platform: Windows Linux](https://img.shields.io/badge/Platform-Windows_Linux-yellow)](#)

![sample](img/sample.png)

OllamaKit provides reusable components for building applications with local AI models:

- **Ollama API client** - asynchronous model management, REST requests and SSE streaming.
- **LLM Agent** - multi-step execution, projects, context management, conversation history and tool calling.
- **Agent Planning** - task decomposition, nested steps, plan management, progress tracking and interactive interviews.
- **Extensible Tool System** - built-in tools, custom tools, file operations, Git, shell, web and skill access.
- **Agent Skills** - on-demand skill catalog, local skill management and skills.sh search/download.
- **Interactive Terminal** - shell integration, agent sessions, Markdown rendering, projects and persistent chat workspaces.
- **Settings and Persistence** - JSON configuration for all components, project/chat storage and application-specific skill storage.
- **Configuration Helpers** - runtime configuration, command handling and built-in help.
- **Localization** - translation catalogs for 28 languages and host-controlled language selection.

The components can be used independently or combined into a complete AI-powered application.

---

## Requirements

- **Lazarus** 3.x or newer (developed against Lazarus 4.8 with Free Pascal 3.2.2).
- **Free Pascal Compiler** (FPC) 3.2.x.
- Required Lazarus packages:

| Package | Purpose |
|---|---|
| `LCLBase` | Base Lazarus class library support |
| `IDEIntf` | Design-time integration and component registration |
| `helpers` | General helper utilities |
| `toolkit` | HTTP, networking and string utilities |
| `netkit` | OS helpers, settings directories, dialogs, network helpers and update checks |

These are the packages declared as required by `ollamakit.lpk`. Their own dependencies must also be available; in
particular, `toolkit` uses the Synapse HTTP units (`httpsend`, `blcksock`), so the corresponding Synapse package such as
`laz_synapse` must be installed.

---

## Main Functionality

### Ollama API Client

- Asynchronous model list refresh and background operations.
- Model lifecycle management: pull, start, stop, delete, update, copy, clone and create.
- Real-time download progress reporting, including detailed status and layer progress.
- Model metadata, parameters, capabilities and thinking modes inspection.
- Benchmark (performance test) execution and stored benchmark results.
- Running model monitoring and state change notifications.
- Model grouping, favorites, aliases, pull history and pending pull tracking.
- Server connection management and health checks.
- Chat and generate requests with streaming and non-streaming modes and configurable thinking modes.
- Typed error handling and connection retry logic for transient failures.
- Request statistics: token usage, cached prompt tokens, prompt/eval generation counts and timing information.
- Optional popup menu integration for model management operations.

### LLM Agent

- Multi-step agent execution loop.
- Four execution modes: Talk, Task, Plan and Interview.
- Streaming responses with thinking and content callbacks.
- Dynamic tool registration and JSON schema generation.
- Built-in file, shell, Git, web, interactive, planning and Agent Skills tools.
- Task planning with steps and nested substeps, progress tracking and plan updates.
- Multi-chat and multi-project support with independent chat state.
- Persistent chat and project storage and restoration.
- Automatic context tracking, continuation/summarization strategies and history compaction.
- Workspace instructions (`AGENTS.md` or a configurable file name) and project/chat-specific prompts.
- Configurable tool permissions and execution restrictions: root sandbox, path aliases, sensitive-file blocking,
  disabled feature groups and individually disabled tools.
- Parallel execution of read-only tool batches (`ParallelToolExecution`).
- Tool previews for file reads and writes, and input suggestions for the terminal.
- Persistent component settings and `OnSettingsChanged` notifications.
- Cancellation and execution limits.
- Detailed execution statistics.

### Agent Planning

- Create and update execution plans with an optional goal, steps and nested substeps.
- Insert, remove and update individual steps with `update_plan`.
- Track step and substep status, results and current progress.
- Complete individual steps and substeps; parent steps complete automatically.
- Keep plans associated with individual chats.
- Notify the host application about plan changes.
- Support interactive interviews for gathering missing requirements.
- Create or clear manual plans from the terminal (`set plan`).

### Interactive Terminal

- Interactive console command loop with line editing, multi-line input and input history.
- Shell command execution and output capture.
- Agent-driven sessions with host event routing.
- Multiple shell environments with automatic detection, forced prefixes and shell switching.
- Built-in commands for chats, projects, skills, settings, models and Ollama management.
- Chat and project workspaces with switching, renaming and deletion.
- Markdown rendering, syntax-aware output formatting, diff previews and tool execution visualization.
- Thinking window, tool argument/result rendering and execution statistics.
- Configurable shell history sharing with the agent context.
- Language selection hooks and terminal cursor style configuration.
- Scroll position preservation and deferred output.
- Batch execution mode and one-shot startup scripts.
- Configurable colors, labels, prompt/statistics templates and tool call formatting.

---

## Architecture

OllamaKit separates the API layer, agent execution engine, tool system and terminal interface.

### Component Architecture

```mermaid
flowchart TB
    subgraph UI["APPLICATION LAYER"]
        direction LR
        APP["Host Application"]
        TERM["TTermManager<br/>Interactive Terminal"]
    end

    subgraph AGENT["AGENT EXECUTION LAYER"]
        direction LR
        AG["TOllamaAgent<br/>Agent Loop"]
        CHAT["TAgentChat<br/>Chats / Projects / History"]
        PLAN["TAgentPlan<br/>Execution Plan"]
        SKILLS["TAgentSkillsManager<br/>Agent Skills"]
    end

    subgraph TOOLS["TOOL SYSTEM"]
        direction LR
        EXEC["TAgentToolExecutor<br/>Dispatch"]
        REG["TAgentToolRegistry<br/>Definitions & Schemas"]
        RUNTIME["TAgentToolRuntime<br/>Execution"]
        CUSTOM["User Tools<br/>TAgentTools"]
    end

    subgraph API["OLLAMA API LAYER"]
        direction LR
        OM["TOllamaManager<br/>HTTP / SSE"]
        SERVER["Ollama Server<br/>LLM Models"]
    end

    subgraph SUPPORT["SUPPORT MODULES"]
        direction LR
        CONFIG["AgentConfig"]
        UTILS["OllamaUtils"]
        CONSTS["OllamaConsts"]
        SETTINGS["Settings<br/>JSON Persistence"]
    end

    APP --> TERM
    APP --> AG
    APP --> OM

    TERM <-->|Input / Output / Events| AG

    AG <--> CHAT
    AG <--> PLAN
    AG <--> SKILLS

    AG --> EXEC
    EXEC --> REG
    EXEC --> RUNTIME
    EXEC --> CUSTOM

    AG <-->|Chat / Streaming / Usage| OM
    OM <-->|REST / SSE| SERVER

    CONFIG -.-> AG
    CONFIG -.-> TERM
    UTILS -.-> AG
    UTILS -.-> RUNTIME
    CONSTS -.-> OM
    CONSTS -.-> TERM
    SETTINGS -.->|Save / Load| OM
    SETTINGS -.->|Save / Load| AG
    SETTINGS -.->|Save / Load| TERM

    classDef ui fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef agent fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef tools fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef api fill:#ede9fe,stroke:#7c3aed,color:#4c1d95
    classDef support fill:#f1f5f9,stroke:#64748b,color:#334155

    class APP,TERM ui
    class AG,CHAT,PLAN,SKILLS agent
    class EXEC,REG,RUNTIME,CUSTOM tools
    class OM,SERVER api
    class CONFIG,UTILS,CONSTS,SETTINGS support
```

### **Component Responsibilities**

| Component            | Responsibility                                                     |
| -------------------- | ------------------------------------------------------------------ |
| `TOllamaManager`     | Ollama API communication and model lifecycle management            |
| `TOllamaAgent`       | Agent execution, projects, context, history, skills and tool orchestration |
| `TAgentChat`         | Independent chat state, history, plan, prompts and terminal data   |
| `TAgentPlan`         | Plan goals, steps, substeps and progress                           |
| `TAgentToolRegistry` | Tool definitions, aliases and JSON schema generation               |
| `TAgentToolRuntime`  | Built-in tool implementation                                       |
| `TAgentToolExecutor` | Tool call dispatch and execution                                   |
| `TAgentTools`        | User-defined tool collection                                       |
| `TAgentSkillsManager`| Installed skill catalog and skills.sh search/download              |
| `TTermManager`       | Interactive terminal, shell integration, project/chat host         |
| `AgentConfig`        | Configuration display, runtime property access, help and command docs |
| `Settings`           | JSON persistence for components, projects and chats                |
| `OllamaUtils`        | Shared types, utility, path and security functions                 |
| `OllamaConsts`       | Shared constants, menu identifiers and resource strings            |

### **Execution Flow**

1. The host application sends input to `TOllamaAgent` directly or through `TTermManager`.
2. The agent builds the current system prompt (base, project and chat prompts, workspace instructions, skills catalog)
   and prepares the conversation context, including the context prelude and shell history when configured.
3. `TOllamaManager` sends the request to Ollama.
4. The model returns content, thinking or tool calls.
5. Tool calls are dispatched through `TAgentToolExecutor` and `TAgentToolRuntime`. Read-only tools may run in
   parallel when `ParallelToolExecution` is enabled.
6. The result is added to the conversation and returned to the model.
7. The agent continues until completion, cancellation, an error or an execution limit.
8. Events notify the host about streaming output, tool execution, plans and completion.

`TOllamaAgent` does not depend on the terminal interface. `TTermManager` is one possible host implementation and can be replaced by another application-specific interface.

## **Components**

### **1.&#x20;**`TOllamaManager`**&#x20;(**`src/ollamamanager.pas`**)**

**Purpose:** asynchronous Ollama API client responsible for HTTP communication, model lifecycle management, streaming requests and server state monitoring.

#### **Main Properties**

| Property                     | Type                    | Description                                                          |
| ---------------------------- | ----------------------- | -------------------------------------------------------------------- |
| `AppName`                    | `string`                | Application name used to locate the settings directory               |
| `SaveConfig`                 | `Boolean`               | Enables automatic loading and saving of component configuration      |
| `BaseURL`                    | `string`                | Ollama server address                                                |
| `PopupMenu`                  | `TPopupMenu`            | Popup menu that receives model management items; may be `nil`        |
| `Active`                     | `Boolean`               | Enables or disables connection attempts and popup operations         |
| `KeepAlive`                  | `Integer`               | Model keep-alive value, `-1` means unlimited, `0` unload after request|
| `NumCtx`                     | `Integer`               | Context window size sent with requests, `0` uses the model default   |
| `ThinkMode`                  | `TOllamaThinkMode`      | Model thinking mode: default, on, off, low, medium or high           |
| `AutoRefresh`                | `Boolean`               | Refreshes model lists before menu display                            |
| `ConnectionTimeout`          | `Integer`               | Connection timeout in milliseconds                                   |
| `RequestTimeout`             | `Integer`               | Regular API request timeout in milliseconds                          |
| `ModelTimeout`               | `Integer`               | Model start/stop timeout in milliseconds                             |
| `PullTimeout`                | `Integer`               | Pull stream timeout in milliseconds, `0` uses `RequestTimeout`       |
| `MenuSections`               | `TOllamaMenuSections`   | Visible popup menu sections                                          |
| `MonitorModelState`          | `Boolean`               | Enables periodic monitoring of running model state                   |
| `MonitorInterval`            | `Integer`               | Model monitoring interval in milliseconds                            |
| `InstalledModels`            | `TStringList`           | Installed model names                                                |
| `RunningModels`              | `TStringList`           | Currently running model names                                        |
| `Groups`                     | `TStringList`           | Model group assignments, stored as `ModelName=GroupName`             |
| `Favorites`                  | `TStringList`           | Favorite model names shown first in the model list                   |
| `ModelAliases`               | `TStringList`           | Model aliases, stored as `ModelName=Alias`                           |
| `PullHistory`                | `TStringList`           | Previously pulled models and their history                           |
| `TestResults`                | `TStringList`           | Stored benchmark results, stored as `ModelName=GenerationRate`       |
| `PendingPulls`               | `TStringList`           | Pull operations tracked by the manager; writable                   |
| `IsConnected`                | `Boolean`               | Connection state                                                     |
| `IsConnecting`               | `Boolean`               | Connection attempt state                                             |
| `LastPromptEvalCount`        | `Integer`               | Prompt tokens reported by the last completed request                 |
| `LastEvalCount`              | `Integer`               | Generated (eval) tokens reported by the last completed request       |
| `LastPromptEvalCachedCount`  | `Int64`                 | Cached prompt tokens reported by the last completed request          |
| `LastPromptEvalDuration`     | `Int64`                 | Prompt evaluation duration reported by the last request              |
| `LastEvalDuration`           | `Int64`                 | Generation duration reported by the last request                     |
| `LastTotalDuration`          | `Int64`                 | Total duration reported by the last request                          |
| `LastLoadDuration`           | `Int64`                 | Model load duration reported by the last request                     |
| `LastUsageTotal`             | `Integer`               | Last total token usage                                               |
| `LastRequestStats`           | `string`                | Raw request diagnostics from the last request                        |
| `InfoGridLineColor`          | `TColor`                | Line color of model information grids                               |
| `InfoAlternateColor`         | `TColor`                | Alternate row color of model information grids                       |

#### **Main Methods**

| Method                              | Description                                                                 |
| ----------------------------------- | --------------------------------------------------------------------------- |
| `RefreshModels`                     | Starts an asynchronous refresh of installed and running model lists         |
| `PullModel`                         | Starts an asynchronous model download                                       |
| `CancelPullModel`                   | Cancels an active model download                                            |
| `DeleteModel`                       | Deletes an installed model                                                  |
| `StartModel` / `StopModel`          | Starts or stops a model                                                     |
| `Connect` / `Disconnect`            | Controls server connection                                                  |
| `Generate`                          | Non-streaming generate request                                              |
| `Chat`                              | Non-streaming chat request                                                  |
| `ChatStream`                        | Streaming chat request with content/thinking callbacks and optional tools   |
| `ChatWithTools`                     | Streaming or non-streaming chat request with tools and explicit thinking mode |
| `ShowModel`                         | Retrieves raw model metadata JSON                                           |
| `GetVersion`                        | Retrieves Ollama server version                                             |
| `CopyModel`                         | Copies an existing model                                                    |
| `CloneModel`                        | Creates a model using the source model and edited parameters                |
| `CreateModel`                       | Creates a model from Modelfile content                                      |
| `TestModel`                         | Runs a benchmark request and returns the response with statistics           |
| `LoadModelSync` / `UnloadModelSync` | Synchronous model loading and unloading                                     |
| `GetModelContextLength`             | Gets the context length of a loaded model                                   |
| `GetRunningModelJson`               | Gets cached running model JSON, fetching on a cache miss                    |
| `CheckServerReachableQuick`         | Quick TCP-only reachability check                                           |
| `ResetUsage`                        | Resets usage statistics                                                     |
| `SaveConfiguration` / `LoadConfiguration` | Saves or loads this manager's settings using the `Settings` unit      |
| `BeginSettingsUpdate` / `EndSettingsUpdate` | Suspends/resumes autosave and notifications during bulk updates      |

#### **Events**

| Event                  | Description                                                                        |
| ---------------------- | ---------------------------------------------------------------------------------- |
| `OnModelsRefreshed`    | Model lists have been refreshed; receives old and new model lists                  |
| `OnError`              | API or connection error with typed error kind; never raises                        |
| `OnPullProgress`       | Model download progress percentage                                                 |
| `OnPullProgressDetail` | Detailed pull status with completed/total bytes and percentage                     |
| `OnConnecting`         | Background connection or refresh attempt started                                   |
| `OnConnected`          | Connection established and model lists refreshed                                   |
| `OnDisconnected`       | Manager disconnected                                                               |
| `OnModelStart`         | Model start operation completed (includes external flag, success and error message)|
| `OnModelStop`          | Model stop operation completed (includes external flag, success and error message) |
| `OnModelUpdated`       | Model update completed with `murUpdated`, `murUnchanged` or `murUnknown`           |
| `OnModelTesting`       | Model benchmark started                                                            |
| `OnMenuUpdating`       | Popup menu is about to be rebuilt                                                  |
| `OnMenuUpdated`        | Popup menu rebuild completed                                                       |
| `OnSettingsChanged`    | Persistent manager settings have changed                                            |

The popup menu supports pull (including cancellation), update, benchmark, start/stop, stop-all, clone, delete, copy name,
alias rename, grouping, favorites, model information, keep-alive settings, server address and connect/disconnect
operations. `MenuSections` controls which top-level sections are shown.

Settings are loaded and saved through `AppName`, `SaveConfig` and the `Settings` unit. When configuration has been
loaded with `LoadConfiguration` (or `LoadSettings`) and `SaveConfig` is `True`, changes to persistent properties are
saved automatically and `OnSettingsChanged` is fired. `BeginSettingsUpdate` and `EndSettingsUpdate` suppress these
notifications while a batch of properties is being applied.

### **2.&#x20;**`TOllamaAgent`**&#x20;(**`src/ollamaagent.pas`**)**

**Purpose:** multi-step LLM agent that manages conversations, context, execution plans and tool calls.

The agent is independent of the user interface. It communicates with the host through events and execution callbacks.

#### **Agent Modes**

`TAgentMode` defines four execution modes:

| Mode          | Description                       |
| ------------- | --------------------------------- |
| `amTalk`      | Normal conversational interaction; tool execution is disabled |
| `amTask`      | Task-oriented execution with the available tools              |
| `amPlan`      | Plan-based task execution using planning tools                |
| `amInterview` | Interactive information gathering before task execution       |

The active mode influences the agent's instructions and the effective tool set. In `amPlan`, finishing is disabled and
interactive questions are available only until a plan is submitted. In `amInterview`, planning tools are always
available: before a plan exists, `ask_user` and `finish` are hidden; while a plan is active, task tools (files, shell,
Git, web, skills) are hidden so the agent can conduct the interview; after the plan is completed, normal task tools are
restored. `suggest_input` is disabled during interviews. `Mode` can be changed at runtime, cycled with `Ctrl+Space` in the
terminal and is stored per chat.

#### **Main Properties**

| Property               | Type                    | Description                                                                 |
| ---------------------- | ----------------------- | --------------------------------------------------------------------------- |
| `AppName`              | `string`                | Application name used for settings, project and skill directories           |
| `SaveConfig`           | `Boolean`               | Enables automatic loading and saving of component configuration             |
| `DisableChatAutoSave`  | `Boolean`               | Disables automatic project/chat saving (for temporary sessions)             |
| `OllamaManager`        | `TOllamaManager`        | Ollama API client                                                           |
| `ModelName`            | `string`                | Model used by the agent                                                     |
| `SystemPrompt`         | `string`                | Base system instructions                                                    |
| `ProjectName`          | `string`                | Current project name                                                        |
| `DefaultProject`       | `string`                | Startup project preference stored in settings                               |
| `DefaultChat`          | `string`                | Startup chat preference stored in settings                                  |
| `ProjectPrompt`        | `string`                | Project-specific instructions                                               |
| `Mode`                 | `TAgentMode`            | Current execution mode                                                      |
| `MaxSteps`             | `Integer`               | Maximum agent iterations; `0` means unlimited (planning has its own limit) |
| `MaxPlanRequests`      | `Integer`               | Maximum model requests in planning mode                                     |
| `RequestTimeout`       | `Integer`               | Per-request timeout in milliseconds; `0` uses the manager default           |
| `Streaming`            | `Boolean`               | Enables streaming responses                                                 |
| `ThinkMode`            | `TOllamaThinkMode`      | Model thinking mode                                                         |
| `EnabledTools`         | `TAgentFeatures`        | Enabled tool groups                                                         |
| `DisabledFeatures`     | `TAgentFeatures`        | Feature groups temporarily disabled without changing the tool schema        |
| `DisabledTools`        | `TStringList`           | Individually disabled tool names                                            |
| `RootPath`             | `string`                | Root directory for file tools; empty uses the process working directory     |
| `ToolPathAliases`      | `TStringList`           | Virtual path aliases in `alias=relative_target` form                        |
| `Tools`                | `TAgentTools`           | User-defined tools                                                          |
| `WebOptions`           | `TAgentWebOptions`      | Web access configuration                                                    |
| `SkillsOptions`        | `TAgentSkillsOptions`   | Agent Skills search/download configuration                                  |
| `KeepHistory`          | `Boolean`               | Preserves history between runs                                              |
| `IncludeLocalDateTime` | `Boolean`               | Includes local date and time in each user request                           |
| `History`              | `string`                | JSON conversation history of the active chat                                |
| `ContextPrelude`       | `string`                | Optional context prepended to the next user message, cleared after use      |
| `LoadAgentsMd`         | `Boolean`               | Loads workspace instruction files into the system prompt                    |
| `AgentsFileName`       | `string`                | Workspace instruction file name, default `AGENTS.md`                        |
| `AllowAccessToSystem`  | `Boolean`               | Allows file tools to access paths outside `RootPath`                        |
| `BlockSensitiveFiles`  | `Boolean`               | Blocks access to sensitive files such as `.ssh/`, `.env`, keys              |
| `ExecShellInfo`        | `string`                | Default shell executable provided to the agent                              |
| `ExecCommandTimeout`   | `Integer`               | Shell command timeout in milliseconds; `0` means no limit                   |
| `MaxToolOutputBytes`   | `Integer`               | Maximum tool output size in bytes                                           |
| `PreviewLimit`         | `Integer`               | Maximum preview string length; `0` means unlimited                          |
| `ParallelToolExecution`| `Boolean`               | Runs batches of parallel-safe tools concurrently                            |
| `Log`                  | `Boolean`               | Enables diagnostic logging                                                  |
| `LogToolResult`        | `Boolean`               | Emits tool result previews through the log channel                          |
| `Done`                 | `Boolean`               | `True` when no agent run is active                                          |
| `ActiveChat`           | `TAgentChat`            | Active conversation                                                         |
| `ChatCount`            | `Integer`               | Number of chats in the active project                                       |
| `Chats`                | `TAgentChat`            | Access to chats by index                                                    |
| `ContextUsed`          | `Integer`               | Tokens reported as used by the last step                                    |
| `ContextTotal`         | `Integer`               | Configured context window size in tokens                                    |
| `ContextPercent`       | `Integer`               | Context usage percentage                                                    |
| `ContextUsedKb`        | `Integer`               | Context usage in approximate kilobytes                                      |
| `ContextTotalKb`       | `Integer`               | Context window size in approximate kilobytes                                |
| `ContextStrategy`      | `TAgentContextStrategy` | Context handling strategy: continue (`acsContinue`) or summarize (`acsSummarize`) |
| `ContextReserve`       | `Integer`               | Tokens reserved for the context warning and final answer                    |
| `RunStats`             | `TAgentRunStats`        | Last execution statistics                                                   |
| `FinalAnswer`          | `string`                | Final answer from the last run                                              |

#### **Tool Features**

`TAgentFeatures` controls built-in tool groups:

| Feature         | Description                |
| --------------- | -------------------------- |
| `afFileTools`   | File operations            |
| `afExecCommand` | Shell command execution    |
| `afGit`         | Git operations             |
| `afInteractive` | Interactive user questions |
| `afFinish`      | Explicit task completion   |
| `afWebTools`    | Web search and fetching    |
| `afPlanning`    | Execution plan management  |
| `afSkills`      | Agent Skills search, download and loading |

Individual tools can also be disabled using `DisabledTools`.

#### **Main Methods**

| Method                     | Description                                                                     |
| -------------------------- | ------------------------------------------------------------------------------- |
| `RunAsync`                 | Starts asynchronous agent execution in a background thread                      |
| `Run`                      | Executes the agent synchronously and returns the final answer                   |
| `Cancel`                   | Cancels the active run between steps or during streaming                        |
| `ClearHistory`             | Clears the active chat history                                                  |
| `RemoveLastExchange`       | Removes the last user message and all following messages                        |
| `NewChat`                  | Creates and activates a new chat                                                |
| `SwitchChat`               | Switches to an adjacent chat by index delta                                     |
| `SwitchProject`            | Switches to an adjacent project, wrapping around the project list               |
| `MoveActiveChat`           | Moves the active chat in the chat list                                          |
| `DeleteActiveChat`         | Deletes the active chat and activates another one                               |
| `DeleteChat`               | Deletes a chat by name                                                          |
| `ClearChats`               | Removes all chats without creating a new one                                    |
| `SaveChatsToFile`          | Saves all chats to one JSON file                                                |
| `LoadChatsFromFile`        | Loads chats from one JSON file                                                  |
| `LoadChatsFromFiles`       | Loads separate chat files and selects the startup chat                          |
| `SaveChatToFile`           | Saves one chat (or the active chat) to a JSON file                              |
| `LoadChatFromFile`         | Loads one chat from a JSON file and activates it                                |
| `SaveProjectData`          | Saves project metadata and all project chats                                    |
| `LoadProjectData`          | Loads project metadata and chats without changing the terminal directory        |
| `HandleProjectCommand`     | Handles project management commands (new, set, rename, remove, prompts)         |
| `BuildSystemPrompt`        | Builds the effective system prompt (base, project, chat, workspace, skills)     |
| `BuildUserMessagePrelude`  | Builds dynamic context and instructions prepended to the current user message   |
| `BuildPlanInstruction`     | Builds planning instructions                                                    |
| `BuildContinuationHistory` | Builds compact history for task continuation                                    |
| `BuildSummarizedHistory`   | Builds summarized history while preserving tool calls and write results         |
| `RefreshContextInfo`       | Refreshes model context window information                                      |
| `ResetUsage`               | Resets usage counters                                                           |
| `DispatchTool`             | Dispatches a tool call by name and JSON arguments                               |
| `DispatchToolWithPreview`  | Dispatches a tool call and also returns its display preview                     |
| `BuildToolsSchemaJson`     | Builds tool JSON schemas                                                        |
| `BuildToolsNames`          | Returns available tool names                                                    |
| `BuildUnknownToolError`    | Builds an actionable error with available tools and hints                       |
| `ModelSupportsTools`       | Checks whether the selected model supports tool calling                         |
| `SummarizeMessages`        | Summarizes a JSON array of conversation messages                                |
| `ExecuteCommand`           | Executes a shell command, capturing stdout/stderr and the exit code              |
| `LogLine` / `DoLog`        | Writes diagnostic log lines (gated by `Log`, or directly through `OnLog`/stderr)|
| `BuildSkillsCatalog`       | Returns the catalog of installed skills                                         |
| `GetSkill` / `CreateSkill` / `SetSkill` / `RemoveSkill` | Reads, creates, edits and removes installed skills         |
| `SearchSkills` / `FetchSkill` | Searches skills.sh and downloads/installs a skill by ID                     |
| `SaveConfiguration` / `LoadConfiguration` | Saves or loads agent settings through the `Settings` unit         |
| `BeginSettingsUpdate` / `EndSettingsUpdate` | Suspends/resumes autosave and notifications during bulk updates       |

#### **Events**

| Event             | Description                                                                       |
| ----------------- | --------------------------------------------------------------------------------- |
| `OnLog`           | Diagnostic log output; if unassigned, log lines go to stderr                       |
| `OnContextUsage`  | Context usage updates (`AUsed`, `ATotal`)                                          |
| `OnRoute`         | Approval or rejection of a chat step or tool call                                  |
| `OnChunk`         | Streaming response content                                                         |
| `OnThinking`      | Streaming thinking content                                                         |
| `OnToolCall`      | Tool call notification with name, arguments, index and total count                 |
| `OnToolPreview`   | Display preview of a file/tool operation (read content, diff, error preview)       |
| `OnToolResult`    | Tool execution result                                                              |
| `OnPlan`          | Plan state changes with operation, plan JSON, completed step ID and completion flag|
| `OnExecCommand`   | Host shell execution callback; host executes the command and returns the result    |
| `OnAskUser`       | Interactive question callback; host returns the answer                             |
| `OnSuggestInput`  | Receives text from `suggest_input` for insertion into the user input field         |
| `OnFinish`        | Agent execution completion with reason, final answer and error message             |
| `OnChatChanged`   | Active chat changed (switched, created, deleted or restored)                       |
| `OnSettingsChanged` | Persistent agent settings have changed                                           |

#### **Chat Management**

Each `TAgentChat` maintains independent working state.

Chat data includes:

- Chat name and identifier.
- Conversation history.
- Working directory.
- Execution plan.
- Agent mode.
- Chat-specific prompt.
- Prompt draft.
- Prompt state and session-active flag (tracks unsaved activity).
- Terminal history.
- Shell operation log.
- Terminal output.
- Context usage information.
- Terminal output position markers.

Chats belong to projects. They can be saved individually, collectively or as part of a project, and restored later.
`SaveChatToFile` skips chats whose session has not been marked active since the last save. See
**Settings and Projects** below for the storage layout.

### **3. Agent Planning**

Planning is an integrated part of the agent execution system.

The agent can create a structured plan, maintain its progress and use it to guide subsequent execution.

#### **Plan Operations**

| Operation     | Description                             |
| ------------- | --------------------------------------- |
| Submit plan   | Creates a new plan with an optional goal, steps and nested substeps; can replace an existing plan only when it is completed |
| Update plan   | Modifies the plan with exactly one operation: `insert`, `remove` or `update` |
| Complete step | Marks an executable step or substep as completed and records its result |
| Complete plan | Automatically marks the plan as completed when all steps and substeps are completed |

#### **Planning Features**

- Plans are associated with individual chats.
- A plan can contain an optional goal and multiple steps with nested substeps.
- A step has an identifier, title, description, status and result. Parent steps group substeps; a parent completes
  automatically when all of its substeps are completed.
- The plan tracks `current_step` and `current_substep`, and its status is `executing` or `completed`.
- `update_plan` supports only `insert`, `remove` and `update` operations. Completed steps cannot be modified or removed,
  active steps cannot be removed, and omitted fields remain unchanged.
- The agent can update the plan as requirements change while preserving existing steps, statuses, results and substeps.
- The host receives plan changes through `OnPlan`.
- The terminal renders plan changes and completion states.
- `MaxPlanRequests` limits planning operations.
- A manual plan can be created or cleared from the terminal with `set plan` (one step per line, indentation for
  substeps) and inspected with `get plan`.

Planning tools (`submit_plan`, `update_plan`, `complete_step`) are registered through `TAgentToolRegistry` and executed
through the standard tool execution pipeline.

#### **Interview Mode**

Interview mode provides an interactive way to collect requirements before or during task execution.

The agent creates an interview plan, asks questions one by one through `ask_user`, receives answers from the host and
uses the collected information to refine its understanding and plan. While the interview plan is active, task tools are
hidden; once the plan is completed, normal task execution tools are restored. `suggest_input` is disabled during
interviews.

The host application controls the interaction through `OnAskUser`.

### **4. AgentTools (**`src/agenttools.pas`**)**

**Purpose:** modular tool subsystem responsible for tool definitions, JSON schemas, execution and user-defined extensions.

The tool system separates registration, execution and dispatch.

#### **Architecture**

| Class                   | Responsibility                                                               |
| ----------------------- | ---------------------------------------------------------------------------- |
| `TAgentTool`            | Base tool definition                                                         |
| `TAgentFileTool`        | File tools                                                                   |
| `TAgentExecTool`        | Shell execution tool                                                         |
| `TAgentGitTool`         | Git tools                                                                    |
| `TAgentInteractiveTool` | Interactive tools (`ask_user`, `suggest_input`)                              |
| `TAgentFinishTool`      | Task completion                                                              |
| `TAgentPlanTool`        | Planning operations                                                          |
| `TAgentWebTool`         | Web operations                                                               |
| `TAgentSkillTool`       | Agent Skills tools (`skill_search`, `skill_fetch`, `load_skill`)             |
| `TAgentWebOptions`      | Persistent web tool options (search URL, user agent, limits, host blocking)  |
| `TAgentSkillsOptions`   | Persistent skill search/download options                                     |
| `TAgentSkillsManager`   | Installed skills catalog, local skill files and skills.sh integration        |
| `TAgentUserTool`        | User-defined tool                                                            |
| `TAgentTools`           | User tool collection                                                         |
| `TAgentToolRegistry`    | Tool registration, aliases and schema generation                             |
| `TAgentToolRuntime`     | Built-in tool execution                                                      |
| `TAgentToolExecutor`    | Tool call dispatch                                                           |

#### **Built-in Tool Categories**

**File Operations**

- `list_files` - list a directory (non-recursive) and report a local instruction file when present.
- `glob` - recursive file matching by mask (capped at 2000 results).
- `grep` - search text inside files with literal/regex detection, case and mask options, result limits and skipping
  of `.git`, `node_modules`, `bin` and `obj`.
- `open_agents_md` (alias `read_agents_md`) - read the nearest workspace instruction file.
- `open_file` (aliases `read_file`, `read_file_lines`) - open a file, a line range or explicit start/count, with
  byte limits and optional binary reading.
- `file_info` - size, modification time and type of a file or directory.
- `write_file` / `edit_file` - write or exact-string edit files (parent directories are created).
- `insert_code` - insert text before a 1-based line number.
- `replace_range` - replace an inclusive 1-based line range.
- `apply_patch` - apply unified diff or Codex patch (`*** Begin Patch` ... `*** End Patch`) content.
- `copy_file` / `move_file` - copy, move or rename files.
- `delete_file` / `create_directory` - remove files and create directory trees.

**Shell Operations**

- `exec_command` - execute a command or multi-line script; the host runs it through `OnExecCommand`.
- Optional shell override per call: `native`, `cmd`, `powershell`, `pwsh` on Windows and `native`, `sh`, `bash`,
  `zsh`, `fish` on Unix-like systems.
- Optional per-call timeout in seconds (1 to 3600); otherwise `ExecCommandTimeout` applies.
- Captures stdout/stderr, enforces `MaxToolOutputBytes` and checks cancellation.

**Git Operations**

- `git_status` - working tree status.
- `git_diff` - unstaged changes, optionally limited to one path.
- `git_log` - recent commits (default 20, maximum 200).
- `git_commit` - stage all changes and create a commit with the message.

**Interactive Operations**

- `ask_user` - ask the host a question and wait for the answer through `OnAskUser`.
- `suggest_input` - place complete ready-to-use text (commands, scripts, prompts, messages) into the terminal input
  field through `OnSuggestInput`. The text is never executed or sent automatically; it is disabled during interviews.

**Planning Operations**

- `submit_plan` - submit a new plan with a goal, steps and optional nested substeps.
- `update_plan` - modify an existing plan using one of `insert`, `remove` or `update`.
- `complete_step` - complete the current executable step or substep and record its result.

**Web Operations**

- `web_fetch` - fetch an HTTP/HTTPS URL using GET and return text content.
- `web_search` - search using the configured URL template (default DuckDuckGo Lite, `{query}` placeholder).
- `TAgentWebOptions` configures `SearchUrl`, `UserAgent`, `RequestTimeout` (default 15000 ms),
  `MaxResponseBytes` (default 65536), `StripHtml` (default `True`), `BlockLocalhost` (default `True`),
  `BlockPrivateIPs` (default `True`) and the `AllowedHosts` whitelist (empty allows any host subject to the blocks).

**Agent Skills Operations**

- `skill_search` - search the configured skills source for a query.
- `skill_fetch` - download and install a skill using an exact `owner/repository/skill` ID.
- `load_skill` - load `SKILL.md` or an additional referenced resource from an installed skill.

See the **Agent Skills** section below for details.

**Completion**

\- Explicitly report task completion and final response.

#### **Tool Definitions**

Each tool contains:

- Name.
- Description.
- Tool kind.
- Feature group.
- JSON parameter schema.
- Parallel execution safety flag.

The registry generates the JSON schema supplied to the model and resolves tool aliases (for example
`read_file` to `open_file` and `read_agents_md` to `open_agents_md`). User-defined tools take priority over built-in
aliases.

File tools resolve relative paths against `RootPath`, support virtual `alias=target` path aliases and honor
`AllowAccessToSystem`, `BlockSensitiveFiles`, `LoadAgentsMd`, `AgentsFileName`, `MaxToolOutputBytes` and
`PreviewLimit`. When `AllowAccessToSystem` is `False`, absolute paths outside the root are rejected. File discovery
respects `.gitignore` rules and skips common build/VCS artifacts.

#### **User-Defined Tools**

Applications can register custom tools through `TAgentTools`.

Each `TAgentUserTool` provides:

- `Name` - tool name.
- `Description` - description for the model.
- `ParametersJson` - JSON parameter schema.
- `OnExecute` - execution callback.

This allows applications to extend the agent without modifying the built-in tool implementation.

### **5. Agent Skills**

Agent Skills provide task-specific instructions that the agent discovers and loads on demand. The feature is
controlled by the `afSkills` feature flag (part of `EnabledTools`) and is configured through `SkillsOptions`.

#### **Skill Storage**

When `TOllamaAgent.AppName` is set, installed skills are stored in the `skills` directory next to the settings file:

```
<settings directory>/
  skills/
    <skill-name>/
      SKILL.md
      references/...   (optional additional documentation)
      scripts/...      (optional scripts, never executed automatically)
```

Each skill is a directory containing `SKILL.md`. The file starts with metadata containing `name` and `description`
followed by the skill instructions. Applications can also use `TAgentSkillsManager` directly with an explicit path.

#### **Behavior**

- Only skill names and descriptions are included in the system prompt catalog; full instructions are loaded on demand
  through `load_skill`.
- The model searches with `skill_search`, installs a skill with `skill_fetch` and reads it with `load_skill`
  (optionally with the `resource` parameter for additional files referenced by `SKILL.md`).
- Downloaded skill scripts are never executed automatically, and skills cannot grant tool permissions.
- Existing skills are not overwritten by `skill_fetch`; skill names and source segments are validated.
- The terminal supports management commands: `skills`, `new skill <name> [text or file]`, `get skill [name]`,
  `set skill <name> from <file>`, `remove skill <name>`, `skill search <query>` and `skill fetch <id>`.
- Help topic: `help skills`.

#### **Options (`TAgentSkillsOptions`)**

| Property         | Default | Description                                                     |
| ---------------- | ------- | --------------------------------------------------------------- |
| `SearchUrl`      | `https://skills.sh/api/search?q={query}&limit={limit}` | Search URL template |
| `DownloadUrl`    | `https://skills.sh/api/download/{owner}/{repository}/{skill}` | Download URL template |
| `UserAgent`      | browser user agent | HTTP User-Agent header sent with requests               |
| `RequestTimeout` | `15000` | Request timeout in milliseconds                                 |
| `MaxResponseBytes` | `65536` | Maximum HTTP response size in bytes                           |
| `SearchLimit`    | `10`    | Maximum number of search results (1 to 100)                     |
| `DetailedSearch` | `True`  | Fetch skill descriptions during search                          |

The agent exposes the same operations programmatically: `BuildSkillsCatalog`, `GetSkill`, `CreateSkill`, `SetSkill`,
`RemoveSkill`, `SearchSkills` and `FetchSkill`.

### **6.&#x20;**`TTermManager`**&#x20;(**`src/termmanager.pas`**)**

**Purpose:** interactive terminal component that provides shell execution, agent interaction, output rendering and chat management.

The terminal acts as an optional host for `TOllamaAgent`.

#### **Input Routing**

The terminal classifies input into:

| Input Type | Description               |
| ---------- | ------------------------- |
| Empty      | Empty input               |
| Built-in   | Internal terminal command |
| Command    | External shell command    |
| Agent      | Text sent to the agent    |

Input routing can be customized through `OnRoute`, which can approve, reject or reclassify the input. Without a
prefix, input is classified automatically using built-in commands, shell builtins, PATH executables and shell syntax.
When `UsePrefixes` is enabled, the following prefixes force routing:

| Prefix | Meaning                                                       |
| ------ | ------------------------------------------------------------- |
| `!`    | Force execution in the currently selected shell               |
| `@`    | Force execution in CMD (Windows)                              |
| `#`    | Force execution in PowerShell                                 |
| `%`    | Force execution in Bash                                       |
| `?`    | Force an agent query                                          |

Entering `@`, `#` or `%` alone switches the active shell when the corresponding executable is available. Prefixes are
stripped before execution.

#### **Built-in Commands**

`BuiltinCommands` holds the internal command names: `cd`, `pwd`, `cls`, `clear`, `new`, `remove`, `help`, `h`, `?`,
`history`, `exit`, `quit`, `set`, `get`, `systemprompt`, `config`, `settings`, `models`, `term`, `ollama`, `skill`,
`skills` and `version`. Applications can add their own names to this list.

Common command groups:

- `set <name> <value>` and `get <name>` read/write agent and terminal properties, including `term.*` settings and
  `term.color.*` color roles. `get term.language` lists configured languages.
- Chat commands: `new`, `set chat <name>`, `set chatname <name>`, `get chat`, `get chatname`,
  `remove chat <name>`, `set chatprompt <text>`, `get chatprompt`.
- Project commands: `new project <name>`, `set project <name>`, `get project`, `set projectname <name>`,
  `remove project <name>`, `set projectprompt <text>`, `get projectprompt`.
- Plan commands: `set plan [text]` creates or clears a manual plan, `get plan` shows it.
- Help: `help`, `help tools`, `help modes`, `help planning`, `help prompts`, `help chats`, `help projects`,
  `help terminal`, `help colors`, `help shortcuts`, `help skills`, `help prefixes`, `help agent`.
- Ollama management: `models`, `ollama list`, `ollama ps`, `ollama show <model>`, `ollama test <model>`,
  `ollama pull <model>`, `ollama rm <model>`, `ollama load <model>`, `ollama unload <model>`,
  `ollama copy <source> <dest>`, `ollama create <name> <modelfile>`, `ollama version`, `ollama help`.
- `config` / `settings` display the current configuration (`config colors` includes color values); `version` fires
  `OnCheckVersion` or prints the application name.

Project commands are handled by `TOllamaAgent.HandleProjectCommand` (see **Settings and Projects**). `OnProjectCommand`
is declared on the terminal for applications that want to receive project command events.

#### **Keyboard Shortcuts**

Key bindings on Windows include:

| Shortcut                               | Action                                            |
| -------------------------------------- | ------------------------------------------------- |
| `Enter`                                | Submit input                                      |
| `Shift+Enter` / `Ctrl+Enter`           | Insert a new line                                 |
| `Ctrl+Up` / `Ctrl+Down`                | Navigate command history                          |
| `Ctrl+Shift+Up` / `Ctrl+Shift+Down`    | First / last history entry                        |
| `Ctrl+Delete`                          | Delete the selected history entry                 |
| `Ctrl+N`                               | Start a new chat                                  |
| `Ctrl+Left` / `Ctrl+Right`             | Switch chats                                      |
| `Ctrl+Shift+Left` / `Ctrl+Shift+Right` | Move the active chat in the chat list             |
| `Ctrl+Shift+Delete`                    | Delete the active chat after confirmation         |
| `Alt+Delete`                           | Clear the current chat                            |
| `Ctrl+Space`                           | Cycle agent modes (talk, task, plan, interview)   |
| `Alt+Left` / `Alt+Right`, `NumPad +/-` | Switch projects                                   |
| `Ctrl+Backspace` / `Alt+Backspace`     | Remove the last input and its displayed result    |
| `PageUp` / `PageDown`                  | Scroll output                                     |
| `Shift+PageUp` / `Shift+PageDown`      | Scroll output by a larger step                    |
| `Alt+PageUp` / `Alt+PageDown`          | Navigate between user messages                    |
| `Esc`                                  | Clear non-empty input                             |
| `Esc`, `Esc`                           | Exit when the prompt is empty or cancel `ask_user`|

`EscDelay` sets the maximum delay between the two Escape presses. `Ctrl+A` selects all input or copies the chat when
the input is empty; `Ctrl+C` copies the selection or cancels the current input; `Ctrl+X` cuts and `Ctrl+V` pastes.
Some shortcuts are ignored while an `ask_user` question is active.

#### **Main Properties**

| Property             | Type                  | Description                                                                   |
| -------------------- | --------------------- | ----------------------------------------------------------------------------- |
| `AppName`            | `string`              | Application name, window title and settings directory identifier              |
| `SaveConfig`         | `Boolean`             | Enables automatic loading and saving of terminal configuration                |
| `Path`               | `string`              | Working directory for shell and file tools; empty uses the process directory   |
| `EffectivePath`      | `string`              | Read-only effective working directory                                         |
| `Prompt`             | `string`              | Prompt template; supports `{info}`, `{model}`, `{default}`, `{path}`, `{shell}`, `{mode}`, `{plan}`, `{project}`, `{chat}`, `{chatindex}` and context placeholders |
| `Welcome`            | `TCaption`            | Multi-line banner printed before the first prompt                              |
| `StartupPrompt`      | `string`              | Optional initial agent request executed once at startup                        |
| `StartupMessage`     | `string`              | Optional message shown once before the welcome banner                          |
| `ThinkingLabel`      | `TCaption`            | Label printed before the thinking block, for example `[Thinking]`              |
| `BatchMode`          | `Boolean`             | Non-interactive one-shot execution mode                                        |
| `ShowThinking`       | `Boolean`             | Shows agent reasoning text; when `False` only `ThinkingLabel` is printed       |
| `KeepScrollPosition` | `Boolean`             | Preserves the current viewport during output                                   |
| `CursorStyle`        | `TTermCursorStyle`    | Terminal cursor style (`tcsDefault`, blinking/steady block/underline/bar, `tcsThickUnderline`) |
| `ShowAgentStats`     | `Boolean`             | Displays final execution statistics                                            |
| `ShowToolOutput`     | `Boolean`             | Displays detailed tool arguments and results                                   |
| `ShowToolRead`       | `Boolean`             | Shows previews of content read by file tools                                   |
| `ShowToolWrite`      | `Boolean`             | Shows previews (diffs) of file changes made by write tools                     |
| `PreviewReadLimit`   | `Integer`             | Maximum length of read-tool previews; `0` means unlimited                      |
| `AgentStatsFormat`   | `string`              | Statistics output template with duration, op, tool, thinking, answer, token, duration and speed placeholders |
| `ToolCall`           | `string`              | Tool call template with `{op}`, `{name}`, `{target}`, `{preview}`, `{args}`, `{result}` and JSON field placeholders |
| `StripEmoji`         | `Boolean`             | Removes emoji and unsupported symbol ranges                                    |
| `StripSpecialChars`  | `Boolean`             | Normalizes terminal characters                                                 |
| `ColorOutput`        | `Boolean`             | Enables colored badges, thinking text and output when supported                |
| `Colors`             | `TTermColorScheme`    | Semantic color palette (`ToolOutput` and `Markdown` sub-schemes)                |
| `Languages`          | `TStringList`         | Host-provided list of available languages                                      |
| `Language`           | `string`              | Selected two-letter language code, validated against `Languages`               |
| `DefaultModelLabel`  | `TCaption`            | Label used in the `{info}` badge when no model is selected                     |
| `WaitSlowHint`       | `TCaption`            | Hint shown when the agent is slow but the server is reachable                  |
| `WaitServerDownHint` | `TCaption`            | Hint shown when the agent is slow and the server is unreachable                |
| `WaitCheckDelayMs`   | `Integer`             | Delay before checking server reachability; `0` disables the check              |
| `BuiltinCommands`    | `TStringList`         | Built-in command names                                                         |
| `History`            | `TStringList`         | Terminal input history                                                         |
| `HistoryMax`         | `Integer`             | Maximum number of input history entries                                        |
| `ShellExec`          | `string`              | Shell executable; defaults to `cmd.exe` on Windows and `/bin/bash` elsewhere   |
| `CommandTimeout`     | `Integer`             | Timeout for user-typed external commands in milliseconds; `0` means no limit   |
| `EscDelay`           | `Integer`             | Delay in milliseconds for the second Esc press; `0` means immediate cancel     |
| `UsePrefixes`        | `Boolean`             | Enables command and agent prefixes                                             |
| `ShellHistory`       | `TAgentShellHistory`  | Shell history sharing options with the agent context prelude                   |
| `SearchPath`         | `Boolean`             | Detects PATH executables and known shell builtins when classifying input       |
| `Agent`              | `TCustomOllamaAgent`  | Attached agent; leave empty to route agent input to `OnAgentExecute`           |
| `LastExitCode`       | `Integer`             | Last command exit code                                                         |
| `AgentResult`        | `string`              | Final batch agent result                                                       |
| `AgentError`         | `string`              | Batch execution error                                                          |
| `Running`            | `Boolean`             | Interactive loop state                                                         |

#### **Shell Integration**

The terminal supports different shell families:

- Windows Command Prompt.
- Windows PowerShell.
- Unix-compatible shells.

Shell detection is handled by shared utilities.

The terminal can select a shell using configured prefixes, reports supported shell switches and provides the
corresponding prompt symbol through `{shell}`.

The current working directory is synchronized with the agent so that shell commands and file tools operate in the same workspace.

`SetStartupScript` validates and configures a one-shot startup script (`.ps1`, `.bat` or `.cmd` on Windows; `.ps1` on
Unix-like systems) and reports errors through its `AErrorMsg` parameter. In interactive mode the terminal also supports
one-shot `StartupPrompt` and `StartupMessage`.

#### **Shell History Sharing**

`ShellHistory` (`TAgentShellHistory`) controls whether recent user shell commands and their output are passed to the
agent as a context prelude:

| Property         | Default | Description                                                  |
| ---------------- | ------- | ------------------------------------------------------------ |
| `Enabled`        | `False` | Share recent shell commands and their output with the agent   |
| `MaxEntries`     | `10`    | Maximum number of shell commands kept in the shared log      |
| `MaxOutputBytes` | `2048`  | Maximum bytes captured per command output                     |
| `ClearOnAgentRun`| `True`  | Clear the shell log after it has been passed to the agent    |

Recorded shell operations are also stored per chat in `TAgentChat.ShellLog`.

#### **Output Rendering**

The terminal supports:

- Streaming content rendering.
- Thinking window rendering.
- Markdown formatting.
- Headings, lists, code blocks and links.
- Tool call headers and arguments.
- Tool results, including formatted JSON and error previews.
- Read previews and write previews (diffs with added/removed line colors).
- Configurable tool call template with placeholders and JSON field substitution.
- Plan visualization.
- Execution statistics.
- Configurable semantic colors for badges, tool output, previews and Markdown syntax.
- Stable long-running hints (`WaitSlowHint`, `WaitServerDownHint`) and server reachability checks.

#### **Scroll Management**

`KeepScrollPosition` controls viewport behavior during output generation.

When enabled:

- The current scroll position is preserved.
- Output can be deferred while the user views previous content.
- Pending output is flushed when the viewport reaches the output cursor.
- Thinking window rendering can be paused when it is outside the visible area.

This allows users to inspect previous output without having the terminal constantly move to the latest message.

#### **Main Methods**

Public methods:

| Method                  | Description                                                                 |
| ----------------------- | --------------------------------------------------------------------------- |
| `Run`                   | Starts the interactive (or one-shot batch) terminal loop and blocks         |
| `Stop`                  | Requests the loop to stop after the current iteration                       |
| `UpdateConsoleTitle`    | Updates the native terminal window title with the current directory         |
| `ResetEscPending`       | Resets pending Escape key state                                             |
| `SetStartupScript`      | Validates and configures a one-shot startup script                          |
| `WriteText`             | Writes raw text without a line ending (`AIsStderr` optional)                |
| `WriteLine`             | Writes text followed by a line ending                                       |
| `RestoreActiveChat`     | Restores terminal buffers and output of the active chat                     |
| `ClearChatBuffers`      | Clears terminal and shell buffers of the active chat                        |
| `SetCursorStyle`        | Sets the terminal cursor shape                                              |
| `SaveConfiguration` / `LoadConfiguration` | Saves or loads terminal settings through the `Settings` unit   |
| `BeginSettingsUpdate` / `EndSettingsUpdate` | Suspends/resumes autosave and notifications during bulk updates |

Protected virtual extension points for descendants include `GetEffectivePath`, `GetPromptText`, `SetColor`, `DoRoute`,
`DoOutput`, `DoAgentExecute`, `DoExit`, `ClassifyLine`, `HandleBuiltin`, `ExecuteCommand`, `ReadLine`, `AddToHistory`,
`IsExternalCommand`, `PumpOutput`, `RecordShellOperation`, `BuildShellContext`, `IsMetaCommand`,
`IsChatControlCommand`, `ProcessMarkdownChunk`, `ProcessMarkdownLine`, `SwitchActiveChat`, `MoveActiveChat` and
`SwitchActiveProject`. `FlushPendingOutput` and `EnsureOutputVisible` are Windows-only internal helpers used by
`KeepScrollPosition`.

#### **Events**

| Event              | Description                                                                                |
| ------------------ | ------------------------------------------------------------------------------------------ |
| `OnRoute`          | Fired before routing each input; host can approve, reject or change the input kind         |
| `OnOutput`         | Fired for every chunk of command/terminal output with an stderr flag                        |
| `OnAgentExecute`   | Fired when input is classified as agent text and no `Agent` is attached                    |
| `OnExit`           | Fired when the interactive loop terminates with the last exit code                          |
| `OnCheckVersion`   | Fired when the `version` command is executed                                                |
| `OnProjectCommand` | Declared project command callback; built-in project commands are handled internally by the agent |
| `OnSettingsChanged`| Fired when a persistent terminal setting changes                                            |
| `OnLanguageChanged`| Fired when the selected `Language` changes or is cleared because it is no longer available  |

### **7.&#x20;**`AgentConfig`**&#x20;(**`src/agentconfig.pas`**)**

**Purpose:** helper functions for runtime configuration, command help, agent property access and model listing.

#### **Functions**

| Function            | Description                                      |
| ------------------- | ------------------------------------------------ |
| `FormatShortHelp`   | Formats short help                               |
| `FormatHelpSection` | Formats a specific help section                  |
| `FormatDetailedHelp`| Formats detailed help for a command or property  |
| `FormatOllamaHelp`  | Formats Ollama command help                      |
| `FormatAgentConfig` | Formats current agent and terminal configuration (optional colored output) |
| `FormatModelsList`  | Formats installed model list                     |
| `IsAgentProperty`   | Checks whether a property name or alias is supported |
| `GetAgentProperty`  | Reads an agent property (including nested web/skills options) |
| `SetAgentProperty`  | Updates an agent property with validation        |
| `GetTermProperty`   | Reads a terminal property                        |
| `SetTermProperty`   | Updates a terminal property with validation      |

These functions back the terminal's `set`, `get`, `help` and `config` commands. They handle property aliases (for
example `model`/`modelname`, `think`/`thinkmode`, `context`/`numctx`, `web.*` and `skills.*` option names), value
parsing and validation. `TModelListCollector` provides event-based model list collection for the `models` command.

### **8. Settings and Projects**

#### `Settings`**&#x20;(**`src/settings.pas`**)**

**Purpose:** persists and restores the configuration of all three components and provides project/chat storage.

The unit uses `AppName` to locate the application settings directory (resolved by `TOS.GetSettingsDirectory` in
`OSUtils`) and stores a JSON document with separate `OllamaManager`, `OllamaAgent` and `TermManager` sections.
Unknown sections are preserved when one section is updated. A legacy `ollama_settings.json` file is supported as a
fallback when no application-specific settings file exists.

#### **Settings Functions**

| Function | Description |
| -------- | ----------- |
| `GetProjectsDirectory(const AAppName: string): string` | Returns the root directory containing all projects and ensures it exists |
| `GetProjectDirectory(const AAppName, AName: string): string` | Returns the directory of the specified project (name sanitized for the filesystem) |
| `GetProjectChatsDirectory(const AAppName, AName: string): string` | Returns the chat directory of the specified project and ensures it exists |
| `DeleteProjectDirectory(const ADirectory: string): boolean` | Recursively deletes a project directory and all its contents |
| `GetProjectChatFileName(AChat: TAgentChat): string` | Returns a safe chat file name based on the chat name and stable ID (`<name>-<id>.json`) |
| `SaveManagerSettings(AManager: TCustomOllamaManager): boolean` | Saves the `OllamaManager` section |
| `SaveAgentSettings(AAgent: TCustomOllamaAgent): boolean` | Saves the `OllamaAgent` section |
| `SaveTermSettings(ATermManager: TCustomTermManager): boolean` | Saves the `TermManager` section |
| `LoadManagerSettings(AManager: TCustomOllamaManager): boolean` | Loads the `OllamaManager` section (also supports legacy root-level settings) |
| `LoadAgentSettings(AAgent: TCustomOllamaAgent; ARestoreActiveChat: boolean = False): boolean` | Loads the `OllamaAgent` section and restores its project chats |
| `LoadTermSettings(ATermManager: TCustomTermManager): boolean` | Loads the `TermManager` section |
| `SaveSettings(AManager, AAgent, ATermManager): boolean` | Saves all enabled (assigned and `SaveConfig`) component configurations |
| `LoadSettings(AManager, AAgent, ATermManager; out FirstRun: boolean; ARestoreActiveChat: boolean = False): boolean` | Loads all enabled component configurations and reports first run (settings file missing) |

`SaveSettings` and `LoadSettings` accept `nil` components and components with `SaveConfig = False`; they skip those
sections. All assigned components must use the same `AppName`, otherwise the combined call fails before changing
anything. `LoadSettings` wraps loading in `BeginSettingsUpdate`/`EndSettingsUpdate` for each assigned component so that
`OnSettingsChanged` is not fired for every restored property.

When a component has been loaded via `LoadConfiguration`/`LoadSettings` and `SaveConfig` is `True`, changing a
persistent property saves its section automatically and fires `OnSettingsChanged`. Empty `AppName` disables settings
and project persistence.

#### **Project and Chat Storage**

The settings directory layout is:

```
<settings directory>/
  <appname>.json                  (or ollama_settings.json fallback)
  projects/
    default/
      project.json
      chats/
        Chat1-1.json
    <other-project>/
      project.json
      chats/
        <name>-<id>.json
  skills/
    <skill-name>/
      SKILL.md
```

- `project.json` stores the project name, project prompt, active chat ID and the list of chats (ID, name, working
  directory and file name).
- Each chat JSON file stores the chat ID and name, working directory, prompt state, conversation history, chat prompt,
  prompt draft, mode, plan, context counters, terminal output, terminal history, shell log and output marks.
- `SaveProjectData` writes the active chat files and removes chat files that no longer belong to the project; it skips
  chats whose session has no unsaved activity. `DisableChatAutoSave = True` turns off automatic project/chat saving and
  is intended for temporary sessions.
- `LoadProjectData` restores project metadata and chats. When `ARestoreActiveChat` is `True`, the previously active
  chat is selected by its stable ID.
- Projects are created, switched, renamed, listed and removed through `TOllamaAgent.HandleProjectCommand` and the
  terminal commands `new project`, `set project`, `set projectname`, `get project`, `remove project` and
  `set/get projectprompt`. Switching projects saves the current project first; removing the current project falls back
  to `default` or another existing project, creating `default` when none remains.
- `DefaultProject` and `DefaultChat` are persisted startup preferences for the host application. If the configured
  project/chat is missing, the agent's normal startup behavior restores the last active project/chat.

#### **Localization**

The `locale` directory contains the gettext template `ollamaconsts.pot` and translation catalogs
`ollamaconsts.<lang>.po` for 28 languages: Arabic, Belarusian, Bulgarian, Chinese, Czech, Danish, Dutch, English,
Finnish, French, German, Greek, Hebrew, Hindi, Indonesian, Italian, Japanese, Korean, Polish, Portuguese (including
Brazilian Portuguese), Romanian, Russian, Spanish, Swedish, Turkish, Ukrainian and Vietnamese. The catalogs are
embedded into `ollamakit.lrs` by `lazres.cmd` using the resource entries in `ollamakit.rc`.

The package provides the language-selection plumbing rather than a fixed UI: `TTermManager.Languages` holds the
available languages, `Language` stores the selected two-letter code (validated against the list, persisted in the
`TermManager` settings section) and `OnLanguageChanged` notifies the host when the selection changes. The host
application applies the chosen catalog to the interface.

### **9. Shared Utilities**

#### `OllamaUtils`**&#x20;(**`src/ollamautils.pas`**)**

Contains shared types and utility functions used throughout the package.

Main areas:

- Agent modes, execution finish reasons, operations, thinking modes and context strategies (`acsContinue`,
  `acsSummarize`).
- Agent features, tool kinds and parallel-safe tool detection, plus tool name normalization/aliases.
- Error kinds and HTTP status classification.
- Shell family detection, cmd batch/PowerShell script creation, PowerShell Base64 encoding and working directory
  synchronization.
- Console output and color handling: palette names, semantic color roles, UTF-8 console writing, emoji stripping,
  cursor helpers, progress bars and terminal output marks.
- UTF-8 validation and safe text file reading/writing with encoding selection, line ranges and size limits.
- File matching: glob normalization, brace expansion, simple `.gitignore` rules and junk-file filtering.
- Sensitive file detection (`.ssh/`, `.env`, keys and similar known secret files).
- HTTP URL and host safety checks: localhost/loopback and private/reserved IP detection, allowed-host checks.
- Conversation history conversion: JSON history data, message preparation, filtering, truncation of older tool
  results, compaction cut points and request message JSON building.
- JSON argument helpers accepting numbers, strings and booleans.
- Agent execution statistics (`TAgentRunStats`), context message helpers and terminal output helpers.
- Mode/context strategy string conversion and parsing.

#### `OllamaConsts`**&#x20;(**`src/ollamaconsts.pas`**)**

Contains shared constants and resource strings used by the components: menu identifiers, monitor intervals, terminal
rendering limits, default messages and the localized UI/help strings (used together with the catalogs in `locale`).

## **Project Structure**

```
ollamakit.lpk
ollamakit.pas
ollamakitregister.pas
ollamakit.lrs
ollamakit.rc

src/
  ollamamanager.pas
  ollamaagent.pas
  termmanager.pas
  agenttools.pas
  agentconfig.pas
  ollamautils.pas
  ollamaconsts.pas

img/
  sample.png

lib/
  <target>/
```

| Unit                    | Description                                |
| ----------------------- | ------------------------------------------ |
| `ollamamanager.pas`     | Ollama API client and model management     |
| `ollamaagent.pas`       | Agent execution engine and chat management |
| `termmanager.pas`       | Interactive terminal                       |
| `agenttools.pas`        | Tool definitions, registry and execution   |
| `agentconfig.pas`       | Configuration and help utilities           |
| `ollamautils.pas`       | Shared types and utility functions         |
| `ollamaconsts.pas`      | Shared constants                           |
| `ollamakitregister.pas` | Design-time component registration         |

## **Using the Components in the Designer**

OllamaKit components can be placed directly on a Lazarus form or data module.

1. Install the `ollamakit` package and its dependencies.
2. Open the Tool Palette.
3. Add the following components:
   - `TOllamaManager`
   - `TOllamaAgent`
   - `TTermManager`
4. Connect the components:

```
TTermManager.Agent
        |
        v
TOllamaAgent
        |
        v
TOllamaAgent.OllamaManager
        |
        v
TOllamaManager
        |
        v
Ollama Server
```

5\. Configure the Ollama server address:

```
OllamaManager.BaseURL := 'http://localhost:11434';
```

6\. Configure the agent:

```
OllamaAgent.ModelName := 'qwen2.5-coder:7b';
OllamaAgent.EnabledTools := [
  afFileTools,
  afExecCommand,
  afGit,
  afInteractive,
  afFinish,
  afWebTools,
  afPlanning
];
```

7\. Configure the terminal:

```
TermManager.Path := GetCurrentDir;
TermManager.Agent := OllamaAgent;
```

8\. Start the terminal:

```
TermManager.Run;
```

`Run` blocks until the interactive loop exits. Component instances should be created and configured on the main thread.

### **Event Integration**

Applications can subscribe to component events to implement custom behavior.

Typical events include:

**OllamaManager**

- `OnError`
- `OnConnected`
- `OnDisconnected`
- `OnModelsRefreshed`
- `OnPullProgress`
- `OnModelStart`
- `OnModelStop`
- `OnModelUpdated`

**OllamaAgent**

- `OnChunk`
- `OnThinking`
- `OnToolCall`
- `OnToolResult`
- `OnPlan`
- `OnFinish`
- `OnExecCommand`
- `OnAskUser`
- `OnContextUsage`
- `OnRoute`
- `OnLog`

**TermManager**

- `OnRoute`
- `OnOutput`
- `OnAgentExecute`
- `OnExit`
- `OnCheckVersion`
- `OnProjectCommand`

The terminal temporarily attaches its event handlers to the agent during execution and restores previous handlers afterwards.

## **Installation**

1. Open `ollamakit.lpk` in Lazarus.
2. Select **Install Package**.
3. Install required dependencies if they are not already available.
4. Restart Lazarus if requested.

The package registers its components and design-time property editors through `OllamaKitRegister`.

## **License**

MIT License - see the `LICENSE` file for details.
