# OllamaKit

**OllamaKit** is a collection of Lazarus / Free Pascal components for building desktop applications around [Ollama](https://ollama.com) - a local and remote large language model (LLM) server.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](https://opensource.org/licenses/MIT)
[![Build with: Lazarus](https://img.shields.io/badge/Build_with-Lazarus-blueviolet)](https://www.lazarus-ide.org/)
[![Platform: Windows Linux](https://img.shields.io/badge/Platform-Windows_Linux-yellow)](#)

![sample](img/sample.png)

OllamaKit provides reusable components for building applications with local AI models:

- **Ollama API client** - asynchronous model management, REST requests and SSE streaming.
- **LLM Agent** - multi-step execution, context management, conversation history and tool calling.
- **Agent Planning** - task decomposition, plan management, progress tracking and interactive interviews.
- **Extensible Tool System** - built-in tools, custom tools, file operations, Git, shell and web access.
- **Interactive Terminal** - shell integration, agent sessions, Markdown rendering and persistent chat workspaces.
- **Configuration Helpers** - runtime configuration, command handling and built-in help.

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
| `laz_synapse` | HTTP transport required by `toolkit` |

---

## Main Functionality

### Ollama API Client

- Asynchronous model list refresh and background operations.
- Model lifecycle management: pull, start, stop, delete, copy, clone and create.
- Real-time download progress reporting.
- Model metadata and parameter inspection.
- Running model monitoring and state change notifications.
- Model grouping and favorites.
- Server connection management and health checks.
- Chat and generate requests with streaming and non-streaming modes.
- Typed error handling and retry logic for transient failures.
- Request statistics and token usage tracking.

### LLM Agent

- Multi-step agent execution loop.
- Four execution modes: Talk, Task, Plan and Interview.
- Streaming responses with thinking and content callbacks.
- Dynamic tool registration and JSON schema generation.
- Built-in file, shell, Git, web and interactive tools.
- Task planning and progress tracking.
- Multi-chat support with independent chat state.
- Persistent chat storage and restoration.
- Automatic context tracking and history compaction.
- Project-specific and workspace instructions.
- Configurable tool permissions and execution restrictions.
- Cancellation and execution limits.
- Detailed execution statistics.

### Agent Planning

- Create and update execution plans.
- Define task goals and individual steps.
- Track step status and completion.
- Complete individual steps and entire plans.
- Keep plans associated with individual chats.
- Notify the host application about plan changes.
- Support interactive interviews for gathering missing requirements.

### Interactive Terminal

- Full-screen style interactive command loop.
- Shell command execution and output capture.
- Agent-driven sessions.
- Multiple shell environments.
- Input routing and built-in commands.
- Markdown rendering and syntax-aware output formatting.
- Thinking window and tool execution visualization.
- Persistent chat workspaces.
- Scroll position preservation and deferred output.
- Batch execution mode.
- Configurable colors, labels and statistics.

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
        CHAT["TAgentChat<br/>Chat State & History"]
        PLAN["TAgentPlan<br/>Execution Plan"]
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
    end

    APP --> TERM
    APP --> AG
    APP --> OM

    TERM <-->|Input / Output / Events| AG

    AG <--> CHAT
    AG <--> PLAN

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

    classDef ui fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef agent fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef tools fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef api fill:#ede9fe,stroke:#7c3aed,color:#4c1d95
    classDef support fill:#f1f5f9,stroke:#64748b,color:#334155

    class APP,TERM ui
    class AG,CHAT,PLAN agent
    class EXEC,REG,RUNTIME,CUSTOM tools
    class OM,SERVER api
    class CONFIG,UTILS,CONSTS support
````

### **Component Responsibilities**

| Component            | Responsibility                                                     |
| -------------------- | ------------------------------------------------------------------ |
| `TOllamaManager`     | Ollama API communication and model lifecycle management            |
| `TOllamaAgent`       | Agent execution, context, history, planning and tool orchestration |
| `TAgentChat`         | Independent chat state, history and execution data                 |
| `TAgentPlan`         | Plan goals, steps and progress                                     |
| `TAgentToolRegistry` | Tool definitions and JSON schema generation                        |
| `TAgentToolRuntime`  | Built-in tool implementation                                       |
| `TAgentToolExecutor` | Tool call dispatch and execution                                   |
| `TAgentTools`        | User-defined tool collection                                       |
| `TTermManager`       | Interactive terminal and agent host                                |
| `AgentConfig`        | Configuration and help utilities                                   |
| `OllamaUtils`        | Shared utility functions                                           |
| `OllamaConsts`       | Shared constants                                                   |

### **Execution Flow**

1. The host application sends input to `TOllamaAgent` directly or through `TTermManager`.
2. The agent builds the current system prompt and prepares the conversation context.
3. `TOllamaManager` sends the request to Ollama.
4. The model returns content, thinking or tool calls.
5. Tool calls are dispatched through `TAgentToolExecutor`.
6. The result is added to the conversation and returned to the model.
7. The agent continues until completion, cancellation, an error or an execution limit.
8. Events notify the host about streaming output, tool execution, plans and completion.

`TOllamaAgent` does not depend on the terminal interface. `TTermManager` is one possible host implementation and can be replaced by another application-specific interface.

## **Components**

### **1.&#x20;**`TOllamaManager`**&#x20;(**`src/ollamamanager.pas`**)**

**Purpose:** asynchronous Ollama API client responsible for HTTP communication, model lifecycle management, streaming requests and server state monitoring.

#### **Main Properties**

| Property            | Type                  | Description                                  |
| ------------------- | --------------------- | -------------------------------------------- |
| `BaseURL`           | `string`              | Ollama server address                        |
| `Active`            | `Boolean`             | Enables or disables connection attempts      |
| `KeepAlive`         | `Integer`             | Model keep-alive value, `-1` means unlimited |
| `NumCtx`            | `Integer`             | Context window size sent with requests       |
| `ThinkMode`         | `TOllamaThinkMode`    | Model thinking mode                          |
| `AutoRefresh`       | `Boolean`             | Refresh model lists before menu display      |
| `ConnectionTimeout` | `Integer`             | Connection timeout in milliseconds           |
| `RequestTimeout`    | `Integer`             | API request timeout                          |
| `ModelTimeout`      | `Integer`             | Model start/stop timeout                     |
| `PullTimeout`       | `Integer`             | Pull stream timeout                          |
| `MenuSections`      | `TOllamaMenuSections` | Visible popup menu sections                  |
| `MonitorModelState` | `Boolean`             | Enables running model monitoring             |
| `MonitorInterval`   | `Integer`             | Model monitoring interval                    |
| `InstalledModels`   | `TStringList`         | Installed model names                        |
| `RunningModels`     | `TStringList`         | Currently running models                     |
| `Groups`            | `TStringList`         | Model group assignments                      |
| `Favorites`         | `TStringList`         | Favorite models                              |
| `IsConnected`       | `Boolean`             | Connection state                             |
| `IsConnecting`      | `Boolean`             | Connection attempt state                     |
| `LastUsageTotal`    | `Integer`             | Last total token usage                       |
| `LastRequestStats`  | `string`              | Raw request statistics                       |

#### **Main Methods**

| Method                              | Description                                 |
| ----------------------------------- | ------------------------------------------- |
| `RefreshModels`                     | Refreshes installed and running model lists |
| `PullModel`                         | Starts an asynchronous model download       |
| `CancelPullModel`                   | Cancels an active model download            |
| `DeleteModel`                       | Deletes an installed model                  |
| `StartModel` / `StopModel`          | Starts or stops a model                     |
| `Connect` / `Disconnect`            | Controls server connection                  |
| `Generate`                          | Non-streaming generate request              |
| `Chat`                              | Non-streaming chat request                  |
| `ChatStream`                        | Streaming chat request                      |
| `ChatWithTools`                     | Chat request with tool support              |
| `ShowModel`                         | Retrieves model metadata                    |
| `GetVersion`                        | Retrieves Ollama version                    |
| `CopyModel`                         | Copies an existing model                    |
| `CloneModel`                        | Creates a model using modified parameters   |
| `CreateModel`                       | Creates a model from Modelfile content      |
| `TestModel`                         | Tests a model with a request                |
| `LoadModelSync` / `UnloadModelSync` | Synchronous model loading and unloading     |
| `GetModelContextLength`             | Gets the context length of a loaded model   |
| `GetRunningModelJson`               | Gets running model information              |
| `CheckServerReachableQuick`         | Quick TCP reachability check                |
| `ResetUsage`                        | Resets usage statistics                     |

#### **Events**

| Event               | Description                                      |
| ------------------- | ------------------------------------------------ |
| `OnModelsRefreshed` | Model lists have been refreshed                  |
| `OnError`           | API or connection error                          |
| `OnPullProgress`    | Model download progress, including percentage    |
| `OnConnecting`      | Connection attempt started                       |
| `OnConnected`       | Connection established and model lists refreshed |
| `OnDisconnected`    | Manager disconnected                             |
| `OnModelStart`      | Model start operation completed                  |
| `OnModelStop`       | Model stop operation completed                   |
| `OnModelUpdated`    | Model update result                              |
| `OnMenuUpdating`    | Popup menu is about to be rebuilt                |
| `OnMenuUpdated`     | Popup menu rebuild completed                     |

The popup menu supports model operations, grouping, favorites, model information, cloning, server controls and download management.

### **2.&#x20;**`TOllamaAgent`**&#x20;(**`src/ollamaagent.pas`**)**

**Purpose:** multi-step LLM agent that manages conversations, context, execution plans and tool calls.

The agent is independent of the user interface. It communicates with the host through events and execution callbacks.

#### **Agent Modes**

`TAgentMode` defines four execution modes:

| Mode          | Description                       |
| ------------- | --------------------------------- |
| `amTalk`      | Normal conversational interaction |
| `amTask`      | Task-oriented execution           |
| `amPlan`      | Plan-based task execution         |
| `amInterview` | Interactive information gathering |

The active mode influences the agent's instructions and execution behavior.

#### **Main Properties**

| Property               | Type               | Description                             |
| ---------------------- | ------------------ | --------------------------------------- |
| `OllamaManager`        | `TOllamaManager`   | Ollama API client                       |
| `ModelName`            | `string`           | Model used by the agent                 |
| `SystemPrompt`         | `string`           | Base system instructions                |
| `ProjectName`          | `string`           | Current project name                    |
| `ProjectPrompt`        | `string`           | Project-specific instructions           |
| `Mode`                 | `TAgentMode`       | Current execution mode                  |
| `MaxSteps`             | `Integer`          | Maximum agent iterations                |
| `MaxPlanRequests`      | `Integer`          | Maximum planning requests               |
| `RequestTimeout`       | `Integer`          | Per-request timeout                     |
| `Streaming`            | `Boolean`          | Enables streaming responses             |
| `ThinkMode`            | `TOllamaThinkMode` | Model thinking mode                     |
| `EnabledTools`         | `TAgentFeatures`   | Enabled tool groups                     |
| `DisabledFeatures`     | `TAgentFeatures`   | Explicitly disabled feature groups      |
| `DisabledTools`        | `TStringList`      | Individually disabled tools             |
| `RootPath`             | `string`           | File operation root directory           |
| `ToolPathAliases`      | `TStringList`      | Virtual path aliases                    |
| `Tools`                | `TAgentTools`      | User-defined tools                      |
| `WebOptions`           | `TAgentWebOptions` | Web access configuration                |
| `KeepHistory`          | `Boolean`          | Preserves history between runs          |
| `IncludeLocalDateTime` | `Boolean`          | Includes local date and time in context |
| `LoadAgentsMd`         | `Boolean`          | Loads workspace instructions            |
| `AgentsFileName`       | `string`           | Workspace instruction filename          |
| `AllowAccessToSystem`  | `Boolean`          | Allows file access outside the root     |
| `BlockSensitiveFiles`  | `Boolean`          | Blocks access to sensitive files        |
| `ExecShellInfo`        | `string`           | Shell information provided to the agent |
| `ExecCommandTimeout`   | `Integer`          | Shell execution timeout                 |
| `MaxToolOutputBytes`   | `Integer`          | Maximum tool output size                |
| `PreviewMaxLength`     | `Integer`          | Maximum preview length                  |
| `Log`                  | `Boolean`          | Enables diagnostic logging              |
| `LogToolResult`        | `Boolean`          | Logs tool result previews               |
| `ActiveChat`           | `TAgentChat`       | Active conversation                     |
| `ChatCount`            | `Integer`          | Number of stored chats                  |
| `Chats`                | `TAgentChat`       | Access to stored chats                  |
| `ContextUsed`          | `Integer`          | Current context usage                   |
| `ContextTotal`         | `Integer`          | Context window size                     |
| `ContextPercent`       | `Integer`          | Context usage percentage                |
| `RunStats`             | `TAgentRunStats`   | Last execution statistics               |
| `FinalAnswer`          | `string`           | Final answer from the last run          |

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

Individual tools can also be disabled using `DisabledTools`.

#### **Main Methods**

| Method                 | Description                                        |
| ---------------------- | -------------------------------------------------- |
| `RunAsync`             | Starts asynchronous agent execution                |
| `Run`                  | Executes the agent and returns the final answer    |
| `Cancel`               | Cancels the active run                             |
| `ClearHistory`         | Clears active chat history                         |
| `RemoveLastExchange`   | Removes the last conversation exchange             |
| `NewChat`              | Creates and activates a new chat                   |
| `SwitchChat`           | Switches between chats                             |
| `MoveActiveChat`       | Moves the active chat in the chat list             |
| `DeleteActiveChat`     | Deletes the active chat                            |
| `DeleteChat`           | Deletes a chat by name                             |
| `ClearChats`           | Removes all chats                                  |
| `SaveChatsToFile`      | Saves all chats to JSON                            |
| `LoadChatsFromFile`    | Loads chats from JSON                              |
| `LoadChatsFromFiles`   | Loads multiple chat files                          |
| `SaveChatToFile`       | Saves one chat                                     |
| `LoadChatFromFile`     | Loads one chat                                     |
| `BuildSystemPrompt`    | Builds the effective system prompt                 |
| `BuildPlanInstruction` | Builds planning instructions                       |
| `RefreshContextInfo`   | Refreshes model context information                |
| `ResetUsage`           | Resets usage statistics                            |
| `DispatchTool`         | Dispatches a tool call                             |
| `BuildToolsSchemaJson` | Builds tool JSON schemas                           |
| `BuildToolsNames`      | Returns available tool names                       |
| `ModelSupportsTools`   | Checks model tool support                          |
| `SummarizeMessages`    | Summarizes conversation messages                   |
| `ExecuteCommand`       | Executes a shell command through the host callback |

#### **Events**

| Event            | Description                                   |
| ---------------- | --------------------------------------------- |
| `OnLog`          | Diagnostic log output                         |
| `OnContextUsage` | Context usage updates                         |
| `OnRoute`        | Approval or rejection of chat/tool operations |
| `OnChunk`        | Streaming response content                    |
| `OnThinking`     | Streaming thinking content                    |
| `OnToolCall`     | Tool call notification                        |
| `OnToolResult`   | Tool execution result                         |
| `OnPlan`         | Plan state changes                            |
| `OnExecCommand`  | Host shell execution callback                 |
| `OnAskUser`      | Interactive question callback                 |
| `OnFinish`       | Agent execution completion                    |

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
- Terminal history.
- Shell operation log.
- Terminal output.
- Context usage information.
- Terminal output position markers.

Chats can be saved individually or collectively and restored later.

### **3. Agent Planning**

Planning is an integrated part of the agent execution system.

The agent can create a structured plan, maintain its progress and use it to guide subsequent execution.

#### **Plan Operations**

| Operation     | Description                             |
| ------------- | --------------------------------------- |
| Submit plan   | Creates a new plan with goals and steps |
| Update plan   | Modifies the existing plan              |
| Complete step | Marks an individual step as completed   |
| Complete plan | Marks the entire plan as completed      |

#### **Planning Features**

- Plans are associated with individual chats.
- A plan can contain an optional goal and multiple steps.
- Steps have identifiers and execution states.
- The agent can update the plan as requirements change.
- Completed steps are tracked independently.
- The host receives plan changes through `OnPlan`.
- The terminal renders plan changes and completion states.
- `MaxPlanRequests` limits planning operations.

Planning tools are registered through `TAgentToolRegistry` and executed through the standard tool execution pipeline.

#### **Interview Mode**

Interview mode provides an interactive way to collect requirements before or during task execution.

The agent can ask questions through `ask_user`, receive answers from the host and use the collected information to refine its understanding and plan.

The host application controls the interaction through `OnAskUser`.

### **4. AgentTools (**`src/agenttools.pas`**)**

**Purpose:** modular tool subsystem responsible for tool definitions, JSON schemas, execution and user-defined extensions.

The tool system separates registration, execution and dispatch.

#### **Architecture**

| Class                   | Responsibility                          |
| ----------------------- | --------------------------------------- |
| `TAgentTool`            | Base tool definition                    |
| `TAgentFileTool`        | File tools                              |
| `TAgentExecTool`        | Shell execution tool                    |
| `TAgentGitTool`         | Git tools                               |
| `TAgentInteractiveTool` | Interactive tools                       |
| `TAgentFinishTool`      | Task completion                         |
| `TAgentPlanTool`        | Planning operations                     |
| `TAgentWebTool`         | Web operations                          |
| `TAgentUserTool`        | User-defined tool                       |
| `TAgentTools`           | User tool collection                    |
| `TAgentToolRegistry`    | Tool registration and schema generation |
| `TAgentToolRuntime`     | Built-in tool execution                 |
| `TAgentToolExecutor`    | Tool call dispatch                      |

#### **Built-in Tool Categories**

**File Operations**

- List files and directories.
- Glob file matching.
- Search file contents.
- Read files and line ranges.
- Read file previews.
- Read workspace instructions.
- Open files.
- Write and edit files.
- Insert code.
- Replace line ranges.
- Apply patches.
- Copy and move files.
- Delete files.
- Create directories.
- Retrieve file information.

**Shell Operations**

- Execute commands through the host application.
- Configure execution timeout.
- Capture command output.
- Check cancellation state.

**Git Operations**

- Git status.
- Git diff.
- Git log.
- Git commit.

**Interactive Operations**

- Ask the user for information.
- Wait for the host response.
- Support cancellation.

**Planning Operations**

- Submit a plan.
- Update a plan.
- Complete individual steps.

**Web Operations**

- Fetch web content.
- Search the web.
- Configure request timeout and response limits.
- Restrict allowed hosts.
- Block localhost and private IP addresses by default.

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

The registry generates the JSON schema supplied to the model.

#### **User-Defined Tools**

Applications can register custom tools through `TAgentTools`.

Each `TAgentUserTool` provides:

- `Name` - tool name.
- `Description` - description for the model.
- `ParametersJson` - JSON parameter schema.
- `OnExecute` - execution callback.

This allows applications to extend the agent without modifying the built-in tool implementation.

### **5.&#x20;**`TTermManager`**&#x20;(**`src/termmanager.pas`**)**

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

Input routing can be customized through `OnRoute`.

#### **Main Properties**

| Property             | Type                 | Description                                  |
| -------------------- | -------------------- | -------------------------------------------- |
| `AppName`            | `string`             | Application title                            |
| `Path`               | `string`             | Current working directory                    |
| `EffectivePath`      | `string`             | Effective working directory                  |
| `Prompt`             | `string`             | Prompt template                              |
| `StartupPrompt`      | `string`             | Initial terminal banner                      |
| `BatchMode`          | `Boolean`            | Enables non-interactive execution            |
| `ShowThinking`       | `Boolean`            | Shows thinking content                       |
| `KeepScrollPosition` | `Boolean`            | Preserves the current viewport during output |
| `ShowAgentStats`     | `Boolean`            | Displays execution statistics                |
| `ShowToolOutput`     | `Boolean`            | Displays tool output                         |
| `ShowToolResult`     | `Boolean`            | Displays tool results                        |
| `AgentStatsFormat`   | `string`             | Statistics output template                   |
| `ToolCall`           | `string`             | Tool call label template                     |
| `ThinkingLabel`      | `string`             | Thinking block label                         |
| `StripEmoji`         | `Boolean`            | Removes unsupported emoji                    |
| `StripSpecialChars`  | `Boolean`            | Normalizes terminal characters               |
| `ColorOutput`        | `Boolean`            | Enables colored output                       |
| `Colors`             | `TTermColorScheme`   | Terminal color configuration                 |
| `DefaultModelLabel`  | `string`             | Label used when no model is selected         |
| `WaitSlowHint`       | `string`             | Slow response hint                           |
| `WaitServerDownHint` | `string`             | Server unavailable hint                      |
| `WaitCheckDelayMs`   | `Integer`            | Server reachability check delay              |
| `BuiltinCommands`    | `TStringList`        | Built-in command list                        |
| `HistoryMax`         | `Integer`            | Maximum input history entries                |
| `ShellExec`          | `string`             | Default shell executable                     |
| `CommandTimeout`     | `Integer`            | External command timeout                     |
| `EscDelay`           | `Integer`            | Double-Esc cancellation delay                |
| `UsePrefixes`        | `Boolean`            | Enables command and agent prefixes           |
| `ShellHistory`       | `TAgentShellHistory` | Shell history passed to the agent            |
| `SearchPath`         | `Boolean`            | Enables executable lookup through PATH       |
| `Agent`              | `TCustomOllamaAgent` | Attached agent                               |
| `LastExitCode`       | `Integer`            | Last command exit code                       |
| `AgentResult`        | `string`             | Final batch agent result                     |
| `AgentError`         | `string`             | Batch execution error                        |
| `Running`            | `Boolean`            | Interactive loop state                       |

#### **Shell Integration**

The terminal supports different shell families:

- Windows Command Prompt.
- Windows PowerShell.
- Unix-compatible shells.

Shell detection is handled by shared utilities.

The terminal can select a shell using configured prefixes and provides the corresponding prompt symbol.

The current working directory is synchronized with the agent so that shell commands and file tools operate in the same workspace.

Startup scripts can be configured using `SetStartupScript`.

#### **Output Rendering**

The terminal supports:

- Streaming content rendering.
- Thinking window rendering.
- Markdown formatting.
- Headings, lists, code blocks and links.
- Tool call headers and arguments.
- Tool results.
- Plan visualization.
- Execution statistics.
- Configurable semantic colors.

#### **Scroll Management**

`KeepScrollPosition` controls viewport behavior during output generation.

When enabled:

- The current scroll position is preserved.
- Output can be deferred while the user views previous content.
- Pending output is flushed when the viewport reaches the output cursor.
- Thinking window rendering can be paused when it is outside the visible area.

This allows users to inspect previous output without having the terminal constantly move to the latest message.

#### **Main Methods**

| Method                 | Description                          |
| ---------------------- | ------------------------------------ |
| `Run`                  | Starts the interactive terminal loop |
| `Stop`                 | Stops the terminal loop              |
| `WriteText`            | Writes text without a line ending    |
| `WriteLine`            | Writes a line                        |
| `SetStartupScript`     | Configures a one-shot startup script |
| `RestoreActiveChat`    | Restores active chat output          |
| `ClearChatBuffers`     | Clears terminal chat buffers         |
| `SwitchActiveChat`     | Switches active chat                 |
| `MoveActiveChat`       | Moves the active chat                |
| `ClassifyLine`         | Classifies user input                |
| `ExecuteCommand`       | Executes a shell command             |
| `HandleBuiltin`        | Handles built-in commands            |
| `DoRoute`              | Routes input                         |
| `DoOutput`             | Processes command output             |
| `ProcessMarkdownChunk` | Processes streaming Markdown         |
| `ProcessMarkdownLine`  | Processes one Markdown line          |
| `FlushPendingOutput`   | Flushes deferred output              |
| `EnsureOutputVisible`  | Moves the viewport to current output |

#### **Events**

| Event              | Description                |
| ------------------ | -------------------------- |
| `OnRoute`          | Input routing callback     |
| `OnOutput`         | Command output callback    |
| `OnAgentExecute`   | Agent execution callback   |
| `OnExit`           | Terminal exit notification |
| `OnCheckVersion`   | Version check callback     |
| `OnProjectCommand` | Project command callback   |

### **6.&#x20;**`AgentConfig`**&#x20;(**`src/agentconfig.pas`**)**

**Purpose:** helper functions for runtime configuration, command help, agent property access and model listing.

#### **Functions**

| Function            | Description                                      |
| ------------------- | ------------------------------------------------ |
| `FormatShortHelp`   | Formats short help                               |
| `FormatHelpSection` | Formats a specific help section                  |
| `FormatOllamaHelp`  | Formats Ollama command help                      |
| `FormatAgentConfig` | Formats current agent and terminal configuration |
| `FormatModelsList`  | Formats installed model list                     |
| `IsAgentProperty`   | Checks whether a property belongs to the agent   |
| `GetAgentProperty`  | Reads an agent property                          |
| `SetAgentProperty`  | Updates an agent property                        |
| `GetTermProperty`   | Reads a terminal property                        |
| `SetTermProperty`   | Updates a terminal property                      |

`TModelListCollector` provides event-based model list collection.

### **7. Shared Utilities**

#### `OllamaUtils`**&#x20;(**`src/ollamautils.pas`**)**

Contains shared types and utility functions used throughout the package.

Main areas:

- Agent modes and thinking modes.
- Agent features and tool kinds.
- Error classification.
- Shell family detection.
- Console output and color handling.
- UTF-8 and text encoding.
- Safe file reading and writing.
- File pattern matching and `.gitignore` support.
- Sensitive file detection.
- HTTP URL safety checks.
- Conversation history serialization.
- Context message preparation and compaction.
- Agent execution statistics.

#### `OllamaConsts`**&#x20;(**`src/ollamaconsts.pas`**)**

Contains shared constants used by the components, including menu identifiers, monitor intervals and terminal rendering limits.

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