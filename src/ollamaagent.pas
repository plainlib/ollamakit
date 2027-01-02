//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit OllamaAgent;

{$mode objfpc}{$H+}

{$IFDEF DEBUG}
{$R+}{$Q+}
{$ENDIF}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  {$IFDEF UNIX}
  BaseUnix,
  {$ENDIF}
  Classes,
  SysUtils,
  DateUtils,
  Process,
  Controls,
  FileUtil,
  StrUtils,
  LazFileUtils,
  RegExpr,
  fpjson,
  LazUTF8,
  jsonparser,
  OllamaManager,
  OllamaUtils,
  OllamaConsts,
  AgentTools,
  Network,
  StringHelper,
  OSUtils;

type
  {%Region -fold Event handlers }

  TAgentRouteEvent = procedure(Sender: TObject; AOp: TAgentOperation; const APayload: string; var AAllow: boolean) of object;
  TAgentChunkEvent = procedure(Sender: TObject; const AText: string) of object;
  TAgentThinkingEvent = procedure(Sender: TObject; const AText: string) of object;
  TAgentToolCallEvent = procedure(Sender: TObject; const AName, AArgsJson: string; AIndex, ACount: integer) of object;
  TAgentToolPreviewEvent = procedure(Sender: TObject; const AName, APreview: string) of object;
  TAgentToolResultEvent = procedure(Sender: TObject; const AName, AResult: string) of object;
  TAgentPlanEvent = procedure(Sender: TObject; const AOperation, APlanJson, ACompletedStepId: string;
    APlanCompleted: boolean) of object;
  TAgentExecCommandEvent = procedure(Sender: TObject; const ACommand, AShell: string; var AResult: string; var AAllow: boolean) of object;
  TAgentFinishEvent = procedure(Sender: TObject; AReason: TAgentFinishReason; const AAnswer, AErrorMsg: string) of object;
  TAgentAskUserEvent = procedure(Sender: TObject; const AQuestion: string; var AAnswer: string; var AAllow: boolean) of object;
  TAgentSuggestInputEvent = procedure(Sender: TObject; const AText: string) of object;
  TAgentLogEvent = procedure(Sender: TObject; const AText: string) of object;
  TAgentContextUsageEvent = procedure(Sender: TObject; AUsed, ATotal: integer) of object;

  {%EndRegion}

  // Forward declaration
  TAgentChat = class;
  TCustomOllamaAgent = class;

  { Stores the execution plan for one chat }
  TAgentPlan = class
  private
    FJson: string;
    FChat: TAgentChat;
    FFinalizationPending: boolean;
    FCompletionNoticePending: boolean;
  public
    constructor Create(AChat: TAgentChat);
    procedure Clear;
    procedure MarkFinalizationPending;
    function ConsumeFinalization: boolean;
    procedure MarkCompletionNoticePending;
    function ConsumeCompletionNotice: boolean;
    function LoadFromJSON(const AJson: string): boolean;
    function ToJSON: string;
    function IsEmpty: boolean;
  end;

  { Stores all conversation and terminal data for one chat }
  TAgentChat = class
  private
    FID: integer;
    FPlan: TAgentPlan;
    FName: string;
    FWorkingDirectory: string;
    FHistory: string;
    FPromptState: string;
    FChatPrompt: string;
    FPromptDraft: string;
    FTerminalHistory: TStringList;
    FShellLog: TStringList;
    FTerminalOutput: string;
    FContextUsed: integer;
    FContextTotal: integer;
    FOutputMarks: TTerminalOutputMarks;
    FSessionActive: boolean;
    FMode: TAgentMode;
    FArchive: boolean;

    procedure SetName(const AValue: string);
    procedure SetWorkingDirectory(const AValue: string);
    procedure SetHistory(const AValue: string);
    procedure SetChatPrompt(const AValue: string);
    procedure SetPromptDraft(const AValue: string);
    procedure SetTerminalOutput(const AValue: string);
    procedure SetContextUsed(AValue: integer);
    procedure SetContextTotal(AValue: integer);
  public
    constructor Create(AID: integer; const AName: string);
    destructor Destroy; override;

    property ID: integer read FID;
    property Name: string read FName write SetName;
    property WorkingDirectory: string read FWorkingDirectory write SetWorkingDirectory;
    property History: string read FHistory write SetHistory;
    property Plan: TAgentPlan read FPlan;
    // Additional system instructions for this chat
    property ChatPrompt: string read FChatPrompt write SetChatPrompt;
    property PromptDraft: string read FPromptDraft write SetPromptDraft;
    property TerminalHistory: TStringList read FTerminalHistory;
    property ShellLog: TStringList read FShellLog;
    property TerminalOutput: string read FTerminalOutput write SetTerminalOutput;

    procedure MarkSessionActive;
    procedure ResetSessionActive;

    procedure AddOutputMark(const AMark: TTerminalOutputMark);
    procedure IncrementLastOutputMarkShellLogCount;
    function GetLastOutputMark(out AMark: TTerminalOutputMark): boolean;
    procedure DeleteLastOutputMark;
    procedure SetOutputMarkScreenPosition(AIndex, ARow, ACol: integer);
    // Returns True when the chat contains no user-visible or saved data
    function IsEmpty: boolean;

    property OutputMarks: TTerminalOutputMarks read FOutputMarks;
    property ContextUsed: integer read FContextUsed write SetContextUsed;
    property ContextTotal: integer read FContextTotal write SetContextTotal;
    property SessionActive: boolean read FSessionActive;
    property PromptState: string read FPromptState write FPromptState;

    property Mode: TAgentMode read FMode write FMode;
    property Archive: boolean read FArchive write FArchive;
  end;

  { Worker thread that runs one tool call in parallel with others }
  TToolExecThread = class(TThread)
  private
    FAgent: TCustomOllamaAgent;
    FToolName: string;
    FToolArgs: string;
    FResult: string;
    FPreview: string;
    FElapsedMs: QWord;
  protected
    procedure Execute; override;
  public
    constructor Create(AAgent: TCustomOllamaAgent; const AName, AArgs: string);
    property ToolResult: string read FResult;
    property ToolPreview: string read FPreview;
    property ElapsedMs: QWord read FElapsedMs;
  end;

  {%Region -fold Async event delivery through TThread.Queue }

  TAgentCallBase = class
  public
    Agent: TCustomOllamaAgent;
    procedure Invoke; virtual; abstract;
  end;

  TRouteCall = class(TAgentCallBase)
  public
    Op: TAgentOperation;
    Payload: string;
    Allow: boolean;
    procedure Invoke; override;
  end;

  TChunkCall = class(TAgentCallBase)
  public
    Text: string;
    procedure Invoke; override;
  end;

  TContextUsageCall = class(TAgentCallBase)
  public
    Used, Total: integer;
    procedure Invoke; override;
  end;

  TThinkingCall = class(TAgentCallBase)
  public
    Text: string;
    procedure Invoke; override;
  end;

  TToolCallCall = class(TAgentCallBase)
  public
    Name, Args: string;
    Index, Count: integer;
    procedure Invoke; override;
  end;

  TToolPreviewCall = class(TAgentCallBase)
  public
    Name, Preview: string;
    procedure Invoke; override;
  end;

  TToolResultCall = class(TAgentCallBase)
  public
    Name, Result: string;
    procedure Invoke; override;
  end;

  TPlanCall = class(TAgentCallBase)
  public
    Operation: string;
    PlanJson: string;
    CompletedStepId: string;
    PlanCompleted: boolean;
    procedure Invoke; override;
  end;

  TFinishCall = class(TAgentCallBase)
  public
    Reason: TAgentFinishReason;
    Answer, ErrorMsg: string;
    procedure Invoke; override;
  end;

  // Creates and starts a continuation chat after the previous run has finished
  TContinuationCall = class(TAgentCallBase)
  public
    SourceName: string;
    WorkingDirectory: string;
    ChatPrompt: string;
    PromptDraft: string;
    History: string;
    PlanJson: string;
    Mode: TAgentMode;
    procedure Invoke; override;
  end;

  TExecCommandCall = class(TAgentCallBase)
  public
    Command, Shell: string;
    Allow: boolean;
    Result: string;
    procedure Invoke; override;
  end;

  TAskUserCall = class(TAgentCallBase)
  public
    Question: string;
    Answer: string;
    Allow: boolean;
    procedure Invoke; override;
  end;

  TLogCall = class(TAgentCallBase)
  public
    Text: string;
    procedure Invoke; override;
  end;

  {%EndRegion}

  { Worker thread executing one agent run }
  TOllamaAgentThread = class(TThread)
  private
    FAgent: TCustomOllamaAgent;
    FUserText: string;
    FCurrentContent: string;
    FCurrentThinking: string;
    FFirstContentTick: QWord;
    procedure HandleStreamChunk(const AContent: string; var ACancel: boolean);
    procedure HandleFullContent(const AContent: string; var ACancel: boolean);
    procedure HandleThinkingChunk(const AText: string; var ACancel: boolean);
    procedure QueueRoute(AOp: TAgentOperation; const APayload: string; out AAllow: boolean);
    procedure QueueChunk(const AText: string);
    procedure QueueThinking(const AText: string);
    procedure QueueToolCall(const AName, AArgs: string; AIndex, ACount: integer);
    procedure QueueToolPreview(const AName, APreview: string);
    procedure QueueToolResult(const AName, AResult: string);
    procedure QueuePlan(const AOperation, APlanJson, ACompletedStepId: string; APlanCompleted: boolean);
    procedure QueueFinish(AReason: TAgentFinishReason; const AAnswer, AErrorMsg: string);
    procedure QueueContextUsage;
  protected
    procedure Execute; override;
  public
    constructor Create(AAgent: TCustomOllamaAgent; const AUserText: string);
  end;

  { LLM agent with tool-calling loop, independent of any terminal component }
  TCustomOllamaAgent = class(TComponent)
  private
    FOllamaManager: TOllamaManager;
    FModelName: string;
    FSystemPrompt: string;
    FProjectName: string;
    FDefaultProject: string;
    FDefaultChat: string;
    FProjectPrompt: string;
    FAppName: string;
    FDisableChatAutoSave: boolean;
    FSaveConfig: boolean;
    FMaxSteps: integer;
    FMaxPlanRequests: integer;
    FRequestTimeout: integer;
    FEnabledTools: TAgentFeatures;
    FDisabledFeatures: TAgentFeatures;
    FDisabledTools: TStringList;
    FStreaming: boolean;
    FThinkMode: TOllamaThinkMode;
    FRootPath: string;
    FSkillsManager: TAgentSkillsManager;
    FTools: TAgentTools;
    FToolExecutor: TAgentToolExecutor;
    FWebOptions: TAgentWebOptions;
    FSkillsOptions: TAgentSkillsOptions;
    FKeepHistory: boolean;
    FHistory: string;
    FChats: TList;
    FActiveChat: TAgentChat;
    FNextChatID: integer;
    FDone: boolean;
    FCancelled: boolean;
    FFinalAnswer: string;
    FRunStats: TAgentRunStats;
    FRunContextStart: integer;
    FRunContextCheckpoint: integer;
    FRunStartTick: QWord;
    FLog: boolean; // When True, the agent logs every step and event to stderr
    FLogToolResult: boolean; // When True, tool result previews are emitted through the log channel
    FOnLog: TAgentLogEvent; // Host handler for log lines, nil falls back to stderr
    FContextUsed: integer; // Prompt plus generated tokens reported by the last step
    FContextTotal: integer; // Configured context window size in tokens, 0 when unknown
    FContextStrategy: TAgentContextStrategy; // Context handling strategy: continue or summarize
    FContextReserve: integer; // Tokens reserved for the final context warning and answer
    FOnContextUsage: TAgentContextUsageEvent;
    FOnRoute: TAgentRouteEvent;
    FOnChunk: TAgentChunkEvent;
    FOnThinking: TAgentThinkingEvent;
    FOnToolCall: TAgentToolCallEvent;
    FOnToolPreview: TAgentToolPreviewEvent;
    FOnToolResult: TAgentToolResultEvent;
    FOnPlan: TAgentPlanEvent;
    FOnExecCommand: TAgentExecCommandEvent;
    FOnAskUser: TAgentAskUserEvent;
    FOnSuggestInput: TAgentSuggestInputEvent;
    FOnFinish: TAgentFinishEvent;
    FOnChatChanged: TNotifyEvent;
    FOnSettingsChanged: TNotifyEvent;
    FContextPrelude: string; // Optional context prepended to the next user message, cleared after use
    FIncludeLocalDateTime: boolean;
    FCapabilitiesCache: TStringList; // Cached capabilities per model name, "1" means tools supported
    FExecShellInfo: string; // Default shell executable for agent commands
    FExecCommandTimeout: integer; // Timeout in milliseconds, zero means no limit
    FMaxToolOutputBytes: integer; // Maximum tool output size in bytes
    FPreviewLimit: integer; // Maximum preview string length, zero means unlimited
    FParallelToolExecution: boolean; // Execute safe tool batches in parallel
    FLoadAgentsMd: boolean; // Load workspace root AGENTS.md into the system prompt
    FAgentsFileName: string; // File name for project instruction files, standard is AGENTS.md
    FAllowAccessToSystem: boolean; // Allow file tools to reach any path on the system, disable to sandbox to RootPath
    FBlockSensitiveFiles: boolean; // Reject access to well-known secret files like .ssh/, .env, *.key
    FToolPathAliases: TStringList;
    FSettingsUpdateCount: integer;
    FSettingsLoaded: boolean;
    procedure SetToolPathAliases(const AValue: TStringList);
    procedure SetOllamaManager(const AValue: TOllamaManager);
    procedure SetTools(const AValue: TAgentTools);
    procedure SetWebOptions(const AValue: TAgentWebOptions);
    procedure SetSkillsOptions(const AValue: TAgentSkillsOptions);
    function GetRootPath: string;
    procedure SetRootPath(const AValue: string);
    function GetHistory: string;
    procedure SetHistory(const AValue: string);
    function GetChatCount: integer;
    function GetChat(AIndex: integer): TAgentChat;
    function GetChatIndexByID(AID: integer): integer;
    function GetContextPercent: integer;
    function GetContextUsedK: integer;
    function GetContextTotalK: integer;
    procedure SetExecCommandTimeout(AValue: integer);
    procedure SetMaxToolOutputBytes(AValue: integer);
    procedure SetPreviewLimit(AValue: integer);
    procedure SetDisabledTools(const AValue: TStringList);
    procedure SetAppName(const AValue: string);
    procedure SetModelName(const AValue: string);
    procedure SetSystemPrompt(const AValue: string);
    procedure SetProjectName(const AValue: string);
    procedure SetThinkMode(AValue: TOllamaThinkMode);
    procedure SetMaxSteps(AValue: integer);
    procedure SetMaxPlanRequests(AValue: integer);
    procedure SetRequestTimeout(AValue: integer);
    procedure SetStreaming(AValue: boolean);
    procedure SetKeepHistory(AValue: boolean);
    procedure SetLog(AValue: boolean);
    procedure SetLogToolResult(AValue: boolean);
    procedure SetLoadAgentsMd(AValue: boolean);
    procedure SetAgentsFileName(const AValue: string);
    procedure SetAllowAccessToSystem(AValue: boolean);
    procedure SetBlockSensitiveFiles(AValue: boolean);
    procedure SetContextTotal(AValue: integer);
    procedure SetEnabledTools(const AValue: TAgentFeatures);
    procedure OptionsChanged(Sender: TObject);
    function ResolveExecShell(const AShell: string): string;
    function RunExecCommand(const ACommand, AShell: string; ATimeoutMs: integer = -1): string;
    function IsToolCancelled: boolean;
    function GetMode: TAgentMode;
    procedure SetMode(AValue: TAgentMode);
    function IsPlanStatus(const AStatus: string): boolean;
    function GetEffectiveFeatures: TAgentFeatures;
    function BuildDisabledToolsNames: string;
    function ResolveToolName(const AName: string): string;
    function HandlePlanTool(AKind: TAgentToolKind; AArgs: TJSONObject): string;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    // Returns absolute root path for sandboxed file tools
    function GetEffectiveRootPath: string; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // Starts the agent in a background thread, returns immediately
    procedure RunAsync(const AText: string);
    // Runs synchronously, returns the final answer
    function Run(const AText: string): string;
    // Requests cancellation, effective between steps and inside streaming
    procedure Cancel;
    // Clears accumulated history of the active chat
    procedure ClearHistory;
    // Removes the last user message and all following messages
    function RemoveLastExchange: boolean;
    // Deletes the active chat and activates the next available chat
    function DeleteActiveChat: boolean;
    // Deletes a chat by name
    function DeleteChat(const AName: string): boolean;
    // Deletes all chats without creating a new one
    procedure ClearChats;
    // Creates and activates a new chat
    function NewChat(const AName: string = ''): TAgentChat;
    // Switches to the adjacent chat, optionally including archived chats
    function SwitchChat(ADelta: integer; AAllowArchived: boolean = False): boolean;
    // Switches to the adjacent project, wrapping around the project list
    function SwitchProject(ADelta: integer): boolean;
    // Moves the active chat in the chat list without switching it
    function MoveActiveChat(ADelta: integer): boolean;
    // Saves all chats to a JSON file
    function SaveChatsToFile(const AFileName: string): boolean;
    // Loads all chats from a JSON file
    function LoadChatsFromFile(const AFileName: string): boolean;
    // Loads separate chat files and selects the chat for the startup directory
    function LoadChatsFromFiles(AFileNames: TStrings; const AStartupDirectory: string; ACreateStartupChat: boolean = True): boolean;
    // Saves the specified chat to a separate JSON file
    function SaveChatToFile(AChat: TAgentChat; const AFileName: string): boolean;
    // Saves the active chat to a separate JSON file
    function SaveChatToFile(const AFileName: string): boolean;
    // Loads a chat from a separate JSON file and activates it
    function LoadChatFromFile(const AFileName: string): TAgentChat;
    // Saves project metadata and all chats
    function SaveProjectData: boolean;
    // Loads project metadata and its chats without changing the terminal directory
    function LoadProjectData(const AProjectName: string; ARestoreActiveChat: boolean = True): boolean;
    // Handles project management commands
    procedure HandleProjectCommand(const AAction, AValue: string; var AResult: string; var AAllow: boolean);
    // Dispatches one tool call, called by the worker thread
    function DispatchTool(const AName, AArgsJson: string): string; virtual;
    // Dispatches one tool call and returns its display preview separately
    function DispatchToolWithPreview(const AName, AArgsJson: string; out APreview: string): string; virtual;
    // Builds an actionable error listing available tools and hints
    function BuildUnknownToolError(const AName: string): string; virtual;
    // Returns False when the model definitely lacks tool support
    function ModelSupportsTools(out AErrorMsg: string): boolean;
    // Compresses a JSON array of messages into a short summary string
    function SummarizeMessages(const AMessagesJson: string): string;
    // Builds JSON schema array with all available tools
    function BuildToolsSchemaJson: string; virtual;
    // Returns comma-separated list of tool names for diagnostics
    function BuildToolsNames: string; virtual;
    // Writes a diagnostic line to stderr when Log is enabled
    procedure LogLine(const AText: string; const ARole: string = 'agent'); virtual;
    // Emits a log line through OnLog or stderr, no Log flag check
    procedure DoLog(const AText: string); virtual;
    // Builds shell-specific execution instructions
    function BuildExecShellInstructions(const AShell: string): string;
    // Builds current state of dynamic parameters
    function BuildSystemPromptState(ASendTools: boolean): string;
    // Builds permanent agent instructions
    function BuildSystemPrompt(ASendTools: boolean = True): string; virtual;
    // Builds context and dynamic instructions prepended to the current user message
    function BuildUserMessagePrelude(AIncludeContext: boolean = True): string; virtual;
    // Builds the current execution plan instruction
    function BuildPlanInstruction: string; virtual;
    // Builds a compact history for task continuation, preserving user messages,
    // assistant responses and state-changing tool calls with their results.
    function BuildContinuationHistory(const AHistory: string): string;
    // Builds a compact history in the current chat, preserving all tool calls and write results.
    function BuildSummarizedHistory(const AHistory: string): string;
    // Resolves model context window size and updates ContextTotal
    procedure RefreshContextInfo(AQueryOllama: boolean = True);
    // Resets usage counters in the manager and this agent
    procedure ResetUsage;
    // Executes a shell command and captures stdout and stderr
    function ExecuteCommand(const ACommand, AShell: string; out AExitCode: integer; ATimeoutMs: integer = -1): string; virtual;
    // Returns the catalog of installed skills with their names and descriptions
    function BuildSkillsCatalog: string;
    // Loads a skill or one of its additional resources
    function GetSkill(const AName, AResource: string; out AContent, AError: string): boolean;
    // Creates a new skill directory with a SKILL.md template
    function CreateSkill(const AName: string; out AError: string): boolean;
    // Replaces the SKILL.md instructions of an installed skill
    function SetSkill(const AName, AContent: string; out AError: string): boolean;
    // Removes an installed skill and its files
    function RemoveSkill(const AName: string; out AError: string): boolean;
    // Searches skills.sh for skills matching the specified query
    function SearchSkills(const AQuery: string; out AError: string): string;
    // Downloads and installs a skill from skills.sh using its ID
    function FetchSkill(const AID: string; out AError: string): string;
    // Saves component configuration
    function SaveConfiguration: boolean;
    // Loads component settings
    function LoadConfiguration: boolean;
    // Suspends settings notifications while configuration is being loaded or updated
    procedure BeginSettingsUpdate;
    // Resumes settings notifications after configuration loading or updating
    procedure EndSettingsUpdate;
    // Notifies listeners when persistent settings change
    procedure DoSettingsChanged;

    property Done: boolean read FDone;
    property FinalAnswer: string read FFinalAnswer;
    property RunStats: TAgentRunStats read FRunStats;
    property RunContextStart: integer read FRunContextStart;
    property ContextPrelude: string read FContextPrelude write FContextPrelude;
    property IncludeLocalDateTime: boolean read FIncludeLocalDateTime write FIncludeLocalDateTime default True;
    property ExecShellInfo: string read FExecShellInfo write FExecShellInfo;
    property ExecCommandTimeout: integer read FExecCommandTimeout write SetExecCommandTimeout default 30000;
    property MaxToolOutputBytes: integer read FMaxToolOutputBytes write SetMaxToolOutputBytes default 65536;
    property PreviewLimit: integer read FPreviewLimit write SetPreviewLimit default 320;
    property ParallelToolExecution: boolean read FParallelToolExecution write FParallelToolExecution default False;
    property LoadAgentsMd: boolean read FLoadAgentsMd write SetLoadAgentsMd default True;
    property AgentsFileName: string read FAgentsFileName write SetAgentsFileName;
    property AllowAccessToSystem: boolean read FAllowAccessToSystem write SetAllowAccessToSystem default True;
    property BlockSensitiveFiles: boolean read FBlockSensitiveFiles write SetBlockSensitiveFiles default True;
    property History: string read GetHistory write SetHistory;
    property ActiveChat: TAgentChat read FActiveChat;
    property ChatCount: integer read GetChatCount;
    property Chats[AIndex: integer]: TAgentChat read GetChat;
    property ContextUsed: integer read FContextUsed;
    property ContextTotal: integer read FContextTotal write SetContextTotal;
    property ContextPercent: integer read GetContextPercent;
    property ContextStrategy: TAgentContextStrategy read FContextStrategy write FContextStrategy;
    property ContextReserve: integer read FContextReserve write FContextReserve;
    property ContextUsedKb: integer read GetContextUsedK;
    property ContextTotalKb: integer read GetContextTotalK;
    property OllamaManager: TOllamaManager read FOllamaManager write SetOllamaManager;
    property ModelName: string read FModelName write SetModelName;
    property SystemPrompt: string read FSystemPrompt write SetSystemPrompt;
    property ProjectName: string read FProjectName write SetProjectName;
    property DefaultProject: string read FDefaultProject write FDefaultProject;
    property DefaultChat: string read FDefaultChat write FDefaultChat;
    property ProjectPrompt: string read FProjectPrompt write FProjectPrompt;
    property AppName: string read FAppName write SetAppName;
    property DisableChatAutoSave: boolean read FDisableChatAutoSave write FDisableChatAutoSave;
    property SaveConfig: boolean read FSaveConfig write FSaveConfig default True;
    property OnSettingsChanged: TNotifyEvent read FOnSettingsChanged write FOnSettingsChanged;
    property MaxSteps: integer read FMaxSteps write SetMaxSteps default 100;
    property MaxPlanRequests: integer read FMaxPlanRequests write SetMaxPlanRequests default 100;
    property RequestTimeout: integer read FRequestTimeout write SetRequestTimeout default 0;
    property EnabledTools: TAgentFeatures read FEnabledTools write SetEnabledTools default [afFileTools];
    property DisabledFeatures: TAgentFeatures read FDisabledFeatures write FDisabledFeatures default [];
    property DisabledTools: TStringList read FDisabledTools write SetDisabledTools;
    property Streaming: boolean read FStreaming write SetStreaming default True;
    property ThinkMode: TOllamaThinkMode read FThinkMode write SetThinkMode default otmDefault;
    property RootPath: string read GetRootPath write SetRootPath;
    property ToolPathAliases: TStringList read FToolPathAliases write SetToolPathAliases;
    property Tools: TAgentTools read FTools write SetTools;
    property WebOptions: TAgentWebOptions read FWebOptions write SetWebOptions;
    property SkillsOptions: TAgentSkillsOptions read FSkillsOptions write SetSkillsOptions;
    property KeepHistory: boolean read FKeepHistory write SetKeepHistory default True;
    property Log: boolean read FLog write SetLog default False;
    property LogToolResult: boolean read FLogToolResult write SetLogToolResult default True;
    property Mode: TAgentMode read GetMode write SetMode;
    // Events
    property OnLog: TAgentLogEvent read FOnLog write FOnLog;
    property OnContextUsage: TAgentContextUsageEvent read FOnContextUsage write FOnContextUsage;
    property OnRoute: TAgentRouteEvent read FOnRoute write FOnRoute;
    property OnChunk: TAgentChunkEvent read FOnChunk write FOnChunk;
    property OnThinking: TAgentThinkingEvent read FOnThinking write FOnThinking;
    property OnToolCall: TAgentToolCallEvent read FOnToolCall write FOnToolCall;
    property OnToolPreview: TAgentToolPreviewEvent read FOnToolPreview write FOnToolPreview;
    property OnToolResult: TAgentToolResultEvent read FOnToolResult write FOnToolResult;
    property OnPlan: TAgentPlanEvent read FOnPlan write FOnPlan;
    property OnExecCommand: TAgentExecCommandEvent read FOnExecCommand write FOnExecCommand;
    property OnAskUser: TAgentAskUserEvent read FOnAskUser write FOnAskUser;
    property OnSuggestInput: TAgentSuggestInputEvent read FOnSuggestInput write FOnSuggestInput;
    property OnFinish: TAgentFinishEvent read FOnFinish write FOnFinish;
    property OnChatChanged: TNotifyEvent read FOnChatChanged write FOnChatChanged;
  end;

  { Published version of the agent that exposes all properties in the IDE }
  TOllamaAgent = class(TCustomOllamaAgent)
  published
    // Application name used to locate the settings directory
    property AppName;
    // Automatically save and load component configuration
    property SaveConfig;
    // Ollama API client used for chat requests
    property OllamaManager;
    // Model name passed to Ollama, e.g. qwen2.5-coder:7b
    property ModelName;
    // System message sent before the conversation
    property SystemPrompt;
    // Project to open at startup
    property DefaultProject;
    // Chat to open at startup
    property DefaultChat;
    // Maximum number of agent iterations, zero means unlimited
    property MaxSteps;
    // Per-request timeout in ms, 0 means use OllamaManager default
    property RequestTimeout;
    // Enable streaming of content and thinking chunks in real time
    property Streaming;
    // Controls model thinking behavior
    property ThinkMode;
    // Tool groups enabled for this agent, empty means chat only
    property EnabledTools;
    // Tool groups temporarily disabled without changing the tool schema
    property DisabledFeatures;
    // Individual tools temporarily disabled by name
    property DisabledTools;
    // Sandbox directory for file tools, empty means process cwd
    property RootPath;
    // Virtual path aliases resolved relative to RootPath
    property ToolPathAliases;
    // Collection of user-defined tools
    property Tools;
    // Web tools configuration
    property WebOptions;
    // Skills search and download service configuration
    property SkillsOptions;
    // When Messages persist between RunAsync calls
    property KeepHistory;
    // Include the host's local date and time in each user request
    property IncludeLocalDateTime;
    // Load workspace root AGENTS.md into the system prompt
    property LoadAgentsMd;
    // Instruction file name, looked up in the root and in subdirectories
    property AgentsFileName;
    // When False, file tools are sandboxed to RootPath, absolute paths are rejected
    property AllowAccessToSystem;
    // Deny access to well-known secret files like .ssh/, .env, *.key, id_rsa
    property BlockSensitiveFiles;
    // Default shell executable for agent commands
    property ExecShellInfo;
    // Timeout for shell commands, zero means no limit
    property ExecCommandTimeout;
    // Maximum output size of any tool in bytes, default 65536, hard limit 16 MB
    property MaxToolOutputBytes;
    // Maximum preview string length, zero means unlimited
    property PreviewLimit;
    // Execute safe tool batches in parallel
    property ParallelToolExecution;
    // When True, the agent logs every step and event to stderr
    property Log;
    // Emit tool result previews through the log channel, truncated to 500 chars
    property LogToolResult;
    // Receives every log line, host may color or redirect it
    property OnLog;
    // Fired before chat step and each tool call, host may reject
    property OnRoute;
    // Fired for every streamed text chunk from the model
    property OnChunk;
    // Fired for every thinking chunk from the model
    property OnThinking;
    // Fired when the LLM requests a tool, after host approval
    property OnToolCall;
    // Fired with the tool result before it is sent back to the model
    property OnToolResult;
    // Fired for exec_command tool, host executes the command using the selected shell
    property OnExecCommand;
    // Fired for ask_user tool, host shows the question and returns the answer
    property OnAskUser;
    // Fired once when the run terminates for any reason
    property OnFinish;
    // Fired when a persistent setting is changed
    property OnSettingsChanged;
  end;

implementation

uses Settings;

  {%Region -fold TAgentPlan }

constructor TAgentPlan.Create(AChat: TAgentChat);
begin
  inherited Create;
  FChat := AChat;
  FJson := string.Empty;
  FFinalizationPending := False;
  FCompletionNoticePending := False;
end;

procedure TAgentPlan.Clear;
begin
  FFinalizationPending := False;
  FCompletionNoticePending := False;

  if FJson = string.Empty then
    Exit;

  FJson := string.Empty;
  if Assigned(FChat) then
    FChat.MarkSessionActive;
end;

procedure TAgentPlan.MarkFinalizationPending;
begin
  FFinalizationPending := True;
end;

function TAgentPlan.ConsumeFinalization: boolean;
begin
  Result := FFinalizationPending;
  FFinalizationPending := False;
end;

procedure TAgentPlan.MarkCompletionNoticePending;
begin
  FCompletionNoticePending := True;
end;

function TAgentPlan.ConsumeCompletionNotice: boolean;
begin
  Result := FCompletionNoticePending;
  FCompletionNoticePending := False;
end;

function TAgentPlan.LoadFromJSON(const AJson: string): boolean;
var
  Data: TJSONData;
begin
  Result := False;
  Data := nil;

  if Trim(AJson) = string.Empty then
  begin
    Clear;
    Exit(True);
  end;

  try
    try
      Data := GetJSON(AJson);
      if not (Data is TJSONObject) then
        Exit;

      FJson := Data.AsJSON;
      FFinalizationPending := False;
      FCompletionNoticePending := False;

      if Assigned(FChat) then
        FChat.MarkSessionActive;
      Result := True;
    except
      Result := False;
    end;
  finally
    Data.Free;
  end;
end;

function TAgentPlan.ToJSON: string;
begin
  Result := FJson;
end;

function TAgentPlan.IsEmpty: boolean;
begin
  Result := FJson = string.Empty;
end;

{%EndRegion}

{%Region -fold TAgentChat }

constructor TAgentChat.Create(AID: integer; const AName: string);
begin
  inherited Create;
  FID := AID;
  FName := AName;
  FWorkingDirectory := string.Empty;
  FHistory := string.Empty;
  FPromptState := string.Empty;
  FChatPrompt := string.Empty;
  FPromptDraft := string.Empty;
  FMode := amTask;
  FPlan := TAgentPlan.Create(Self);
  FTerminalHistory := TStringList.Create;
  FShellLog := TStringList.Create;
  FTerminalOutput := string.Empty;
  FContextUsed := 0;
  FContextTotal := 0;
  FOutputMarks := nil;
  FSessionActive := False;
  FArchive := False;
end;

destructor TAgentChat.Destroy;
begin
  FPlan.Free;
  FTerminalHistory.Free;
  FShellLog.Free;
  FOutputMarks := nil;
  inherited Destroy;
end;

procedure TAgentChat.MarkSessionActive;
begin
  FSessionActive := True;
end;

procedure TAgentChat.ResetSessionActive;
begin
  FSessionActive := False;
end;

procedure TAgentChat.AddOutputMark(const AMark: TTerminalOutputMark);
var
  Index: integer;
begin
  Index := Length(FOutputMarks);
  SetLength(FOutputMarks, Index + 1);
  FOutputMarks[Index] := AMark;
end;

procedure TAgentChat.IncrementLastOutputMarkShellLogCount;
var
  Index: integer;
begin
  Index := Length(FOutputMarks) - 1;
  if Index >= 0 then
    Inc(FOutputMarks[Index].ShellLogCount);
end;

function TAgentChat.GetLastOutputMark(out AMark: TTerminalOutputMark): boolean;
var
  Index: integer;
begin
  Index := Length(FOutputMarks) - 1;
  Result := Index >= 0;
  if Result then
    AMark := FOutputMarks[Index];
end;

procedure TAgentChat.DeleteLastOutputMark;
var
  Count: integer;
begin
  Count := Length(FOutputMarks);
  if Count > 0 then
    SetLength(FOutputMarks, Count - 1);
end;

procedure TAgentChat.SetOutputMarkScreenPosition(AIndex, ARow, ACol: integer);
begin
  if (AIndex < 0) or (AIndex >= Length(FOutputMarks)) then
    Exit;

  FOutputMarks[AIndex].ScreenRow := ARow;
  FOutputMarks[AIndex].ScreenCol := ACol;
end;

function TAgentChat.IsEmpty: boolean;
var
  AHistory: string;
begin
  // Command AHistory and shell log do not make a chat non-empty
  AHistory := Trim(FHistory);
  Result := ((AHistory = string.Empty) or (AHistory = '[]')) and not TerminalOutputHasText(FTerminalOutput);
end;

procedure TAgentChat.SetName(const AValue: string);
begin
  if FName = AValue then
    Exit;
  FName := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetWorkingDirectory(const AValue: string);
begin
  if FWorkingDirectory = AValue then
    Exit;
  FWorkingDirectory := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetHistory(const AValue: string);
begin
  if FHistory = AValue then
    Exit;
  FHistory := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetChatPrompt(const AValue: string);
begin
  if FChatPrompt = AValue then
    Exit;
  FChatPrompt := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetPromptDraft(const AValue: string);
begin
  if FPromptDraft = AValue then
    Exit;
  FPromptDraft := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetTerminalOutput(const AValue: string);
begin
  if FTerminalOutput = AValue then
    Exit;
  FTerminalOutput := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetContextUsed(AValue: integer);
begin
  if FContextUsed = AValue then
    Exit;
  FContextUsed := AValue;
  MarkSessionActive;
end;

procedure TAgentChat.SetContextTotal(AValue: integer);
begin
  if FContextTotal = AValue then
    Exit;
  FContextTotal := AValue;
  MarkSessionActive;
end;

{%EndRegion}

{%Region -fold TToolExecThread }

constructor TToolExecThread.Create(AAgent: TCustomOllamaAgent; const AName, AArgs: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FAgent := AAgent;
  FToolName := AName;
  FToolArgs := AArgs;
  FResult := string.Empty;
  FPreview := string.Empty;
  FElapsedMs := 0;
  Start;
end;

procedure TToolExecThread.Execute;
var
  StartTime: QWord;
begin
  StartTime := GetTickCount64;
  try
    try
      FResult := FAgent.DispatchToolWithPreview(FToolName, FToolArgs, FPreview);
    except
      on E: Exception do
        FResult := '{"error": ' + E.Message.ToJSON + '}';
    end;
  finally
    FElapsedMs := GetTickCount64 - StartTime;
  end;
end;

{%EndRegion}

{%Region -fold Async event delivery }

procedure TRouteCall.Invoke;
begin
  if Assigned(Agent.FOnRoute) then
  try
    Agent.FOnRoute(Agent, Op, Payload, Allow);
  except
    Allow := False;
  end;
end;

procedure TChunkCall.Invoke;
begin
  try
    if Assigned(Agent.FOnChunk) then
    try
      Agent.FOnChunk(Agent, Text);
    except
      ; // Swallow host handler errors, must not kill the main loop
    end;
  finally
    Free;
  end;
end;

procedure TContextUsageCall.Invoke;
begin
  try
    if Assigned(Agent.FOnContextUsage) then
    try
      Agent.FOnContextUsage(Agent, Used, Total);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TThinkingCall.Invoke;
begin
  try
    if Assigned(Agent.FOnThinking) then
    try
      Agent.FOnThinking(Agent, Text);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TToolCallCall.Invoke;
begin
  try
    if Assigned(Agent.FOnToolCall) then
    try
      Agent.FOnToolCall(Agent, Name, Args, Index, Count);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TToolPreviewCall.Invoke;
begin
  try
    if Assigned(Agent.FOnToolPreview) then
    try
      Agent.FOnToolPreview(Agent, Name, Preview);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TToolResultCall.Invoke;
begin
  try
    if Assigned(Agent.FOnToolResult) then
    try
      Agent.FOnToolResult(Agent, Name, Result);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TPlanCall.Invoke;
begin
  try
    if Assigned(Agent.FOnPlan) then
    try
      Agent.FOnPlan(Agent, Operation, PlanJson, CompletedStepId, PlanCompleted);
    except
      ; // Swallow host handler errors
    end;
  finally
    Free;
  end;
end;

procedure TFinishCall.Invoke;
begin
  try
    if Assigned(Agent.FOnFinish) then
      Agent.FOnFinish(Agent, Reason, Answer, ErrorMsg);

    // Save the active project after each completed agent run
    if not Agent.FDisableChatAutoSave and (Agent.FProjectName <> string.Empty) then
      Agent.SaveProjectData;

    // Log inside Invoke so it runs after the finish handler and before Done is set
    if Agent.FLog then
    begin
      Agent.LogLine(Format('Finish reason=%s answer_len=%d error="%s"', [AgentFinishReasonName(Reason), Length(Answer), ErrorMsg]));
      Agent.DoLog(string.Empty);
    end;
  finally
    Free;
  end;
end;

procedure TContinuationCall.Invoke;
var
  NewChat: TAgentChat;
  ChatName: string;
  Role, Content: string;
  Data: TJSONData;
  Messages: TJSONArray;
  MessageObj: TJSONObject;
  I, Suffix, LastAssistantIndex: integer;
  NameExists: boolean;
  Started: boolean;
  BaseName: string;
  OpenParen, ExistingSuffix: integer;
begin
  Started := False;
  try
    if not Assigned(Agent) then
      Exit;

    // Allow chat creation after the previous run has finished
    Agent.FDone := True;

    // Restore the previous working directory and mode before creating the chat
    Agent.RootPath := WorkingDirectory;
    Agent.Mode := Mode;

    // Generate a unique continuation name
    BaseName := SourceName;
    Suffix := 2;
    OpenParen := LastDelimiter('(', BaseName);

    if (OpenParen > 0) and (Length(BaseName) > OpenParen) and (BaseName[Length(BaseName)] = ')') and
      TryStrToInt(Copy(BaseName, OpenParen + 1, Length(BaseName) - OpenParen - 1), ExistingSuffix) then
    begin
      Delete(BaseName, OpenParen, Length(BaseName) - OpenParen + 1);
      Suffix := ExistingSuffix + 1;
    end;

    repeat
      ChatName := BaseName + '(' + IntToStr(Suffix) + ')';
      NameExists := False;

      for I := 0 to Agent.ChatCount - 1 do
        if SameText(Agent.Chats[I].Name, ChatName) then
        begin
          NameExists := True;
          Break;
        end;

      if NameExists then
        Inc(Suffix);
    until not NameExists;

    NewChat := Agent.NewChat(ChatName);
    if not Assigned(NewChat) then
      Exit;

    NewChat.WorkingDirectory := WorkingDirectory;
    NewChat.ChatPrompt := ChatPrompt;
    NewChat.PromptDraft := PromptDraft;
    NewChat.Mode := Mode;
    NewChat.History := History;
    NewChat.PromptState := string.Empty;

    if PlanJson <> string.Empty then
      NewChat.Plan.LoadFromJSON(PlanJson);

    // Find the final assistant response, which contains the progress summary
    LastAssistantIndex := -1;
    Data := nil;

    try
      Data := GetJSON(History);

      if Data is TJSONArray then
      begin
        Messages := TJSONArray(Data);

        for I := 0 to Messages.Count - 1 do
        begin
          if not (Messages.Items[I] is TJSONObject) then
            Continue;

          MessageObj := TJSONObject(Messages.Items[I]);

          if (MessageObj.Get('role', string.Empty) = 'assistant') and (MessageObj.Get('content', string.Empty) <>
            string.Empty) then
            LastAssistantIndex := I;
        end;

        // Build the complete visible conversation in its original order
        NewChat.TerminalHistory.Clear;
        NewChat.TerminalOutput := rsAgentContinuationStarted + LineEnding + LineEnding;

        for I := 0 to Messages.Count - 1 do
        begin
          if not (Messages.Items[I] is TJSONObject) then
            Continue;

          MessageObj := TJSONObject(Messages.Items[I]);
          Role := MessageObj.Get('role', string.Empty);
          Content := MessageObj.Get('content', string.Empty);

          if Content = string.Empty then
            Continue;

          if Role = 'user' then
          begin
            // Internal context instructions are not part of the visible conversation
            if Content = cAgentContextWarning then
              Continue;

            NewChat.TerminalOutput := NewChat.TerminalOutput + rsAgentContinuationTaskLabel + LineEnding +
              Content + LineEnding + LineEnding;
          end
          else if Role = 'assistant' then
          begin
            if I = LastAssistantIndex then
              NewChat.TerminalOutput := NewChat.TerminalOutput + rsAgentContinuationSummaryLabel +
                LineEnding + Content + LineEnding + LineEnding
            else
              NewChat.TerminalOutput := NewChat.TerminalOutput + 'Assistant:' + LineEnding + Content +
                LineEnding + LineEnding;
          end;
        end;
      end;
    except
      NewChat.TerminalOutput := rsAgentContinuationStarted + LineEnding;
    end;

    Data.Free;

    // Synchronize the agent history with the newly created chat
    Agent.FHistory := History;

    // Persist the new chat before starting the next model request
    if not Agent.DisableChatAutoSave and not Agent.SaveProjectData then
    begin
      Agent.LogLine('Failed to save the continuation chat', 'error');
      Exit;
    end;

    // Notify the terminal so it can display the new chat
    if Assigned(Agent.FOnChatChanged) then
      Agent.FOnChatChanged(Agent);

    Agent.LogLine('Starting continuation chat: ' + ChatName);

    // Start the next task automatically using the carried-over conversation and summary
    Agent.RunAsync('Continue the task from the previous chat. The previous context window was exhausted. ' +
      'Review the carried-over conversation and execution plan. Previous file changes and installed ' +
      'skills are preserved in the tool history. Do not repeat completed work unless verification ' +
      'is necessary. Continue from the current state and use tools normally.');

    Started := not Agent.FDone;
  finally
    if not Started and Assigned(Agent) then
      Agent.FDone := True;

    Free;
  end;
end;

procedure TExecCommandCall.Invoke;
begin
  Allow := True;
  Result := string.Empty;
  if Assigned(Agent.FOnExecCommand) then
  try
    Agent.FOnExecCommand(Agent, Command, Shell, Result, Allow);
  except
    ; // User handler raised, treat as no-op
  end;
end;

procedure TAskUserCall.Invoke;
begin
  Allow := True;
  Answer := '';
  if Assigned(Agent.FOnAskUser) then
  try
    Agent.FOnAskUser(Agent, Question, Answer, Allow);
  except
    Allow := False;
  end;
end;

procedure TLogCall.Invoke;
begin
  try
    if Assigned(Agent) and Assigned(Agent.FOnLog) then
    begin
      try
        Agent.FOnLog(Agent, Text);
      except
        ; // Host handler raised, ignore
      end;
    end
    else
    try
      WriteLn(ErrOutput, Text);
      Flush(ErrOutput);
    except
      ; // Console may be detached, ignore
    end;
  finally
    Free;
  end;
end;

{%EndRegion}

{%Region -fold TOllamaAgentThread }

constructor TOllamaAgentThread.Create(AAgent: TCustomOllamaAgent; const AUserText: string);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  FAgent := AAgent;
  FUserText := AUserText;
  FCurrentContent := '';
  FCurrentThinking := '';
  Start;
end;

procedure TOllamaAgentThread.HandleStreamChunk(const AContent: string; var ACancel: boolean);
begin
  if FAgent.FCancelled then
  begin
    ACancel := True;
    Exit;
  end;

  // Record when the first answer content arrives
  if FAgent.FStreaming and (FFirstContentTick = 0) then
    FFirstContentTick := GetTickCount64;

  FCurrentContent := FCurrentContent + AContent;
  if FAgent.FStreaming then
    QueueChunk(AContent);
end;

procedure TOllamaAgentThread.HandleFullContent(const AContent: string; var ACancel: boolean);
begin
  if FAgent.FCancelled then
  begin
    ACancel := True;
    Exit;
  end;
  FCurrentContent := FCurrentContent + AContent;
  // Non-streaming call, emit full content as one chunk
  QueueChunk(AContent);
end;

procedure TOllamaAgentThread.HandleThinkingChunk(const AText: string; var ACancel: boolean);
begin
  if FAgent.FCancelled then
  begin
    ACancel := True;
    Exit;
  end;

  FCurrentThinking := FCurrentThinking + AText;
  QueueThinking(AText);
end;

procedure TOllamaAgentThread.QueueRoute(AOp: TAgentOperation; const APayload: string; out AAllow: boolean);
var
  Call: TRouteCall;
begin
  AAllow := True;
  if not Assigned(FAgent.FOnRoute) then
    Exit;
  Call := TRouteCall.Create;
  try
    Call.Agent := FAgent;
    Call.Op := AOp;
    Call.Payload := APayload;
    Call.Allow := True;
    TThread.Synchronize(nil, @Call.Invoke);
    AAllow := Call.Allow;
  finally
    Call.Free;
  end;
end;

procedure TOllamaAgentThread.QueueChunk(const AText: string);
var
  Call: TChunkCall;
begin
  // Chunks are visible as streamed text, no separate log line needed
  if not Assigned(FAgent.FOnChunk) then
    Exit;
  Call := TChunkCall.Create;
  Call.Agent := FAgent;
  Call.Text := AText;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueThinking(const AText: string);
var
  Call: TThinkingCall;
begin
  // No per-chunk log here, it would close the thinking block on every chunk
  if not Assigned(FAgent.FOnThinking) then
    Exit;
  Call := TThinkingCall.Create;
  Call.Agent := FAgent;
  Call.Text := AText;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueToolCall(const AName, AArgs: string; AIndex, ACount: integer);
var
  Call: TToolCallCall;
begin
  if not Assigned(FAgent.FOnToolCall) then
    Exit;
  Call := TToolCallCall.Create;
  Call.Agent := FAgent;
  Call.Name := AName;
  Call.Args := AArgs;
  Call.Index := AIndex;
  Call.Count := ACount;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueToolPreview(const AName, APreview: string);
var
  Call: TToolPreviewCall;
begin
  if (APreview = string.Empty) or not Assigned(FAgent.FOnToolPreview) then
    Exit;

  Call := TToolPreviewCall.Create;
  Call.Agent := FAgent;
  Call.Name := AName;
  Call.Preview := APreview;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueToolResult(const AName, AResult: string);
var
  Call: TToolResultCall;
  Display: string;
begin
  FAgent.LogLine(Format('Result name="%s" result_len=%d', [AName, Length(AResult)]), 'tool');

  if FAgent.FLogToolResult then
  begin
    Display := AResult.Preview(FAgent.FPreviewLimit);
    FAgent.DoLog('[' + FormatDateTime('c', Now) + '] [tool] [len=' + IntToStr(UTF8Length(Display)) + '] ' +
      AName + ' result: ' + Display);
  end;

  if not Assigned(FAgent.FOnToolResult) then
    Exit;

  Call := TToolResultCall.Create;
  Call.Agent := FAgent;
  Call.Name := AName;
  Call.Result := AResult;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueuePlan(const AOperation, APlanJson, ACompletedStepId: string; APlanCompleted: boolean);
var
  Call: TPlanCall;
begin
  if not Assigned(FAgent.FOnPlan) then
    Exit;

  Call := TPlanCall.Create;
  Call.Agent := FAgent;
  Call.Operation := AOperation;
  Call.PlanJson := APlanJson;
  Call.CompletedStepId := ACompletedStepId;
  Call.PlanCompleted := APlanCompleted;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueFinish(AReason: TAgentFinishReason; const AAnswer, AErrorMsg: string);
var
  Call: TFinishCall;
begin
  // Synchronize so finish handler and log run before Done is set
  Call := TFinishCall.Create;
  Call.Agent := FAgent;
  Call.Reason := AReason;
  Call.Answer := AAnswer;
  Call.ErrorMsg := AErrorMsg;
  TThread.Synchronize(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.QueueContextUsage;
var
  Call: TContextUsageCall;
begin
  if not Assigned(FAgent.FOnContextUsage) then
    Exit;

  Call := TContextUsageCall.Create;
  Call.Agent := FAgent;
  Call.Used := FAgent.FContextUsed;
  Call.Total := FAgent.FContextTotal;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TOllamaAgentThread.Execute;
const
  // Retry limit for the chat call on transport timeout
  CHAT_MAX_ATTEMPTS = 3;
  // Maximum retries after an empty model response
  MAX_EMPTY_RESPONSE_RETRIES = 2;
  // Maximum retries when a plan step is not explicitly completed
  MAX_PLAN_COMPLETION_RETRIES = 2;
  // Maximum retries when the model does not call ask_user during an interview
  MAX_INTERVIEW_ASK_RETRIES = 2;
var
  Step, I, SavedTimeout, EffectiveMaxSteps: integer;
  ReserveTokens, TriggerTokens: integer;
  PlanRequestCount: integer;
  PromptDelta: integer;
  ContinueAfterRun: boolean;
  SummarizeAfterRun: boolean;
  ContinuationCall: TContinuationCall;
  PlanCompletionRetries: integer;
  InterviewAskRetries: integer;
  PlanTransition: boolean;
  PlanRequestPending: boolean;
  EmptyResponseRetries: integer;
  MessagesArr: TJSONArray;
  MessagesJson, ToolsJson, FinalJson, ErrMsg: string;
  Kind: TOllamaErrorKind;
  Allow: boolean;
  Reason: TAgentFinishReason;
  Data, MessageData, ToolCallsData, FuncData, ArgsData: TJSONData;
  CompactedData: TJSONData;
  ToolCallsArr: TJSONArray;
  ToolCallObj, FuncObj, MsgObj: TJSONObject;
  FinalContent: string;
  CurrentResponseAdded: boolean;
  Attempt: integer;
  ToolResultBytes, ToolResultCut: integer;
  ResolvedCtx: int64;
  SystemPromptText: string;
  UserMessagePrelude: string;
  MsgStr: string;
  CompactedHistory: string;
  SendTools: boolean;
  ToolCount, ToolIdx, CollectIdx: integer;
  ToolNames, ToolArgArr, ToolResultArr, ToolPreviewArr: array of string;
  ToolBatchNames: string;
  ToolAllowArr: array of boolean;
  AllParallelSafe: boolean;
  Threads: TList;
  SupportsTools: boolean;
  UserMessageAdded: boolean;
  ContextToolBytes, ContextThinkingBytes: integer;
  ContextMessages, ContextPercent: integer;
  ChatStartTime, ChatElapsedMs: QWord;
  ChatThinkingMs, ChatAnswerMs: QWord;
  PlanEventOperation: string;
  PlanCompletedStepID: string;
  PlanSnapshot: string;
  PlanCompleted: boolean;
  PlanResultData: TJSONData;
  CurrentPromptState: string;
  InterviewStepID, InterviewError: string;

  function BuildPromptStateDelta(const APreviousState, ACurrentState: string): string;
  var
    OldData, NewData: TJSONData;
    OldObj, NewObj: TJSONObject;
    OldValue, NewValue: TJSONData;
    Changes: TStringList;
    Key, NewText, ModeInstructions: string;
    I: integer;
  begin
    Result := string.Empty;
    OldData := nil;
    NewData := nil;

    try
      try
        OldData := GetJSON(APreviousState);
        NewData := GetJSON(ACurrentState);
      except
        Exit;
      end;

      if not (OldData is TJSONObject) or not (NewData is TJSONObject) then
        Exit;

      OldObj := TJSONObject(OldData);
      NewObj := TJSONObject(NewData);

      // Ignore legacy or incompatible state snapshots
      if OldObj.Get('schema_version', string.Empty) <> NewObj.Get('schema_version', string.Empty) then
        Exit;

      Changes := TStringList.Create;
      try
        // Include only fields whose values have changed
        for I := 0 to NewObj.Count - 1 do
        begin
          Key := NewObj.Names[I];
          NewValue := NewObj.Find(Key);
          OldValue := OldObj.Find(Key);

          if NewValue = nil then
            Continue;

          if OldValue = nil then
          begin
            if NewValue.JSONType = jtString then
              NewText := NewValue.AsString
            else
              NewText := NewValue.AsJSON;

            Changes.Add('- ' + Key + ': ' + NewText);
            Continue;
          end;

          if OldValue.AsJSON = NewValue.AsJSON then
            Continue;

          if NewValue.JSONType = jtString then
            NewText := NewValue.AsString
          else
            NewText := NewValue.AsJSON;

          Changes.Add('- ' + Key + ': ' + NewText);
        end;

        // Report fields that are no longer present
        for I := 0 to OldObj.Count - 1 do
        begin
          Key := OldObj.Names[I];

          if NewObj.Find(Key) = nil then
            Changes.Add('- ' + Key + ': no longer set');
        end;

        if Changes.Count = 0 then
          Exit;

        Result := 'Environment update. The following values have changed and are now authoritative. ' +
          'All other initial system instructions remain unchanged:' + LineEnding + Changes.Text;

        // Replace workflow instructions when the agent mode changes
        if OldObj.Get('mode', string.Empty) <> NewObj.Get('mode', string.Empty) then
        begin
          ModeInstructions := string.Empty;

          if SameText(NewObj.Get('mode', string.Empty), 'talk') then
            ModeInstructions :=
              'Talk mode instructions:' + LineEnding + '- Focus on natural conversation and answering the user''s questions.'
              + LineEnding + '- Use available web tools to search for information and retrieve web pages when useful.' +
              LineEnding + '- Use interactive tools to ask the user questions or suggest text when appropriate.' +
              LineEnding + '- You may call tools multiple times and use their results to refine your answer.' +
              LineEnding + '- Do not inspect or modify files, execute commands, use Git or perform task automation.' +
              LineEnding + '- Do not create or execute plans.' + LineEnding +
              '- Always provide a natural response based on the available information.'
          else if SameText(NewObj.Get('mode', string.Empty), 'task') then
            ModeInstructions :=
              'Task mode instructions:' + LineEnding + '- Complete the user''s requested task using the available tools.' +
              LineEnding + '- Inspect relevant information before making changes.' + LineEnding +
              '- Verify the result and report what was done.'
          else if SameText(NewObj.Get('mode', string.Empty), 'plan') then
            ModeInstructions :=
              'Planning mode instructions:' + LineEnding + '- Understand the request and identify the required work.' +
              LineEnding + '- Create and submit an ordered plan using submit_plan.' + LineEnding +
              '- Do not execute planned work before submitting the plan.'
          else if SameText(NewObj.Get('mode', string.Empty), 'interview') then
            ModeInstructions :=
              'Interview mode instructions:' + LineEnding + '- Submit an ordered question plan before asking questions.' +
              LineEnding + '- Ask exactly one question at a time using ask_user.' + LineEnding +
              '- Do not execute the task until the interview is complete.';

          if ModeInstructions <> string.Empty then
            Result := Result + LineEnding + LineEnding +
              'The following mode instructions replace all previous workflow instructions:' + LineEnding + ModeInstructions;
        end;

        // Explicitly replace shell instructions when the configured shell changes
        if OldObj.Get('exec_shell', string.Empty) <> NewObj.Get('exec_shell', string.Empty) then
        begin
          if NewObj.Get('exec_shell', string.Empty) <> string.Empty then
            Result := Result + LineEnding + LineEnding + 'The default shell changed from "' +
              OldObj.Get('exec_shell', string.Empty) + '" to "' + NewObj.Get('exec_shell', string.Empty) +
              '". ' + 'The following shell instructions replace all previously provided shell-specific instructions. ' +
              'Use only these rules for the current default shell:' + LineEnding +
              FAgent.BuildExecShellInstructions(NewObj.Get('exec_shell', string.Empty))
          else
            Result := Result + LineEnding + LineEnding +
              'The exec_command tool is no longer available. Do not execute shell commands ' +
              'or rely on the previously provided shell instructions.';
        end;

        // Make catalog changes authoritative without repeating unchanged skill instructions
        if OldObj.Get('skills_catalog', string.Empty) <> NewObj.Get('skills_catalog', string.Empty) then
          Result := Result + LineEnding + 'The Skills catalog in this update is authoritative. ' +
            'Skills missing from the current catalog are no longer available.';

        if OldObj.Get('available_tools', string.Empty) <> NewObj.Get('available_tools', string.Empty) then
          Result := Result + LineEnding + 'Only tools in the current available_tools list may be used.';
      finally
        Changes.Free;
      end;
    finally
      OldData.Free;
      NewData.Free;
    end;
  end;

  procedure PrepareNextRequest(AAddLocalDateTime: boolean = True);
  var
    StateDelta: string;
  begin
    // Refresh the available tools for every model request
    SendTools := SupportsTools and (FAgent.GetEffectiveFeatures <> []);

    if SendTools then
      ToolsJson := FAgent.BuildToolsSchemaJson
    else
      ToolsJson := string.Empty;

    // Compare the current prompt state with the last synchronized snapshot
    CurrentPromptState := FAgent.BuildSystemPromptState(SendTools);

    if Assigned(FAgent.FActiveChat) and (FAgent.FActiveChat.PromptState <> CurrentPromptState) then
    begin
      StateDelta := BuildPromptStateDelta(FAgent.FActiveChat.PromptState, CurrentPromptState);

      if StateDelta <> string.Empty then
      begin
        MsgObj := TJSONObject.Create;
        MsgObj.Add('role', 'system');
        MsgObj.Add('content', StateDelta);
        MessagesArr.Add(MsgObj);

        FAgent.LogLine('System prompt state updated', 'system');
      end
      else
        FAgent.LogLine('System prompt state synchronized', 'system');

      // Save the snapshot only after preparing the corresponding update
      FAgent.FActiveChat.PromptState := CurrentPromptState;
    end;

    // Add the current local date and time to every model request
    if AAddLocalDateTime and FAgent.FIncludeLocalDateTime then
    begin
      MsgObj := TJSONObject.Create;
      MsgObj.Add('role', 'system');
      MsgObj.Add('content', 'Current local date and time: ' + FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now));
      MessagesArr.Add(MsgObj);
    end;

    FAgent.LogLine(Format('Tools schema len=%d names=[%s]', [Length(ToolsJson), FAgent.BuildToolsNames]));
  end;

  function CompleteInterviewStep(const AToolResult: string; out AStepID, AError: string): boolean;
  var
    AnswerData, PlanData, StepsData, SubstepsData: TJSONData;
    ResultData: TJSONData;
    PlanObj, StepObj, SubstepObj, Args: TJSONObject;
    Steps, Substeps: TJSONArray;
    CurrentIndex, CurrentSubstep: integer;
    Answer, CompletionResult: string;
  begin
    Result := False;
    AStepID := string.Empty;
    AError := string.Empty;
    ResultData := nil;
    PlanData := nil;
    Args := nil;

    try
      try
        ResultData := GetJSON(AToolResult);
      except
        AError := 'ask_user returned invalid JSON';
        Exit;
      end;

      if not (ResultData is TJSONObject) then
      begin
        AError := 'ask_user returned an invalid result';
        Exit;
      end;

      // Preserve cancelled and failed user interactions
      if TJSONObject(ResultData).Find('error') <> nil then
        Exit;

      AnswerData := TJSONObject(ResultData).Find('answer');

      if (AnswerData = nil) or (AnswerData.JSONType <> jtString) then
      begin
        AError := 'ask_user did not return an answer';
        Exit;
      end;

      Answer := TJSONString(AnswerData).AsString;

      if Trim(Answer) = string.Empty then
      begin
        AError := 'The user answer is empty';
        Exit;
      end;

      if not Assigned(FAgent.FActiveChat) or FAgent.FActiveChat.Plan.IsEmpty then
      begin
        AError := 'The interview plan is missing';
        Exit;
      end;

      PlanData := GetJSON(FAgent.FActiveChat.Plan.ToJSON);

      if not (PlanData is TJSONObject) then
      begin
        AError := 'The interview plan is invalid';
        Exit;
      end;

      PlanObj := TJSONObject(PlanData);
      StepsData := PlanObj.Find('steps');

      if not (StepsData is TJSONArray) then
      begin
        AError := 'The interview plan has no steps';
        Exit;
      end;

      Steps := TJSONArray(StepsData);
      CurrentIndex := PlanObj.Get('current_step', -1);
      CurrentSubstep := PlanObj.Get('current_substep', -1);

      if (CurrentIndex < 0) or (CurrentIndex >= Steps.Count) then
      begin
        AError := 'The current interview step was not found';
        Exit;
      end;

      if Steps.Items[CurrentIndex].JSONType <> jtObject then
      begin
        AError := 'The current interview step is invalid';
        Exit;
      end;

      StepObj := TJSONObject(Steps.Items[CurrentIndex]);
      SubstepsData := StepObj.Find('substeps');

      // Complete the active substep when the current step has substeps
      if (SubstepsData is TJSONArray) and (TJSONArray(SubstepsData).Count > 0) then
      begin
        Substeps := TJSONArray(SubstepsData);

        if (CurrentSubstep < 0) or (CurrentSubstep >= Substeps.Count) then
        begin
          AError := 'The current interview substep was not found';
          Exit;
        end;

        if Substeps.Items[CurrentSubstep].JSONType <> jtObject then
        begin
          AError := 'The current interview substep is invalid';
          Exit;
        end;

        SubstepObj := TJSONObject(Substeps.Items[CurrentSubstep]);
        AStepID := SubstepObj.Get('id', string.Empty);
      end
      else
        AStepID := StepObj.Get('id', string.Empty);

      if AStepID = string.Empty then
      begin
        AError := 'The current interview step has no ID';
        Exit;
      end;

      // Use the actual answer returned by ask_user
      Args := TJSONObject.Create;
      Args.Add('step_id', AStepID);
      Args.Add('result', Answer);

      CompletionResult := FAgent.HandlePlanTool(atkCompleteStep, Args);

      Result := Pos('"ok":true', CompletionResult) > 0;

      if not Result then
        AError := CompletionResult;
    finally
      Args.Free;
      PlanData.Free;
      ResultData.Free;
    end;
  end;

  procedure EmitToolResult(AIndex: integer);
  begin
    // Limit every tool result before it enters the conversation context
    ToolResultBytes := Length(ToolResultArr[AIndex]);
    if ToolResultBytes > FAgent.FMaxToolOutputBytes then
    begin
      ToolResultCut := FAgent.FMaxToolOutputBytes;

      // Avoid cutting a UTF-8 character in the middle
      while (ToolResultCut > 0) and ((Ord(ToolResultArr[AIndex][ToolResultCut + 1]) and $C0) = $80) do
        Dec(ToolResultCut);

      ToolResultArr[AIndex] := Copy(ToolResultArr[AIndex], 1, ToolResultCut) + #10 + '[tool result truncated: original ' +
        IntToStr(ToolResultBytes) + ' bytes, limit ' + IntToStr(FAgent.FMaxToolOutputBytes) + ' bytes]';

      FAgent.LogLine(Format('Tool result truncated: name="%s" original=%d limit=%d bytes',
        [ToolNames[AIndex], ToolResultBytes, FAgent.FMaxToolOutputBytes]), 'tool');
    end;

    // Display the tool preview separately from the model result
    QueueToolPreview(ToolNames[AIndex], ToolPreviewArr[AIndex]);
    QueueToolResult(ToolNames[AIndex], ToolResultArr[AIndex]);

    MsgObj := TJSONObject.Create;
    MsgObj.Add('role', 'tool');
    MsgObj.Add('content', ToolResultArr[AIndex]);
    MsgObj.Add('_current_run', True);
    MessagesArr.Add(MsgObj);
  end;

begin
  UserMessageAdded := False;
  PlanTransition := False;
  PlanRequestPending := True;
  ContinueAfterRun := False;
  SummarizeAfterRun := False;
  CompactedData := nil;
  ContinuationCall := nil;
  Reason := afrError;
  ErrMsg := '';
  FinalContent := '';
  CurrentResponseAdded := False;
  EmptyResponseRetries := 0;
  PlanRequestCount := 0;
  PlanCompletionRetries := 0;
  InterviewAskRetries := 0;
  // Initialize managed array locals to silence compiler hints
  ToolNames := nil;
  ToolArgArr := nil;
  ToolAllowArr := nil;
  ToolResultArr := nil;
  ToolPreviewArr := nil;
  MessagesArr := TJSONArray.Create;
  FAgent.LogLine(Format('Run start model="%s" text_len=%d', [FAgent.ModelName, Length(FUserText)]));
  try
    try
      if FAgent.OllamaManager = nil then
      begin
        Reason := afrModelNotSet;
        ErrMsg := rsAgentManagerNotAssigned;
        FAgent.LogLine('Abort: OllamaManager nil');
        Exit;
      end;
      if Trim(FAgent.ModelName) = '' then
      begin
        Reason := afrModelNotSet;
        ErrMsg := rsAgentModelNameEmpty;
        FAgent.LogLine('Abort: ModelName empty');
        Exit;
      end;

      // Check whether the model supports tool calling
      SupportsTools := FAgent.ModelSupportsTools(ErrMsg);

      if not SupportsTools then
      begin
        // Hard fail when the model itself is missing
        if Pos('is not available on the server', ErrMsg) > 0 then
        begin
          Reason := afrModelNotSet;
          FAgent.LogLine('Abort: ' + ErrMsg);
          Exit;
        end;
        // Model exists but lacks tool support, degrade to chat-only
        if FAgent.FEnabledTools <> [] then
          FAgent.LogLine('Warning: ' + ErrMsg + ', continuing without tools');
      end;

      SendTools := SupportsTools and (FAgent.GetEffectiveFeatures <> []);

      // Load the existing conversation before preparing the system prompt
      if FAgent.FHistory <> string.Empty then
      begin
        Data := nil;
        try
          try
            Data := GetJSON(FAgent.FHistory);
            if (Data <> nil) and (Data.JSONType = jtArray) then
            begin
              for I := 0 to TJSONArray(Data).Count - 1 do
                MessagesArr.Add(TJSONArray(Data).Items[I].Clone);
            end;
          except
            ; // Ignore invalid history
          end;
        finally
          Data.Free;
        end;
      end;

      // Keep only previous requests while preserving system messages
      if not FAgent.KeepHistory then
        FilterHistoryToChat(MessagesArr);

      // Create the initial system message only for a new conversation
      if (MessagesArr.Count = 0) or not (MessagesArr.Items[0] is TJSONObject) or
        (TJSONObject(MessagesArr.Items[0]).Get('role', '') <> 'system') then
      begin
        SystemPromptText := FAgent.BuildSystemPrompt(SendTools);

        MsgObj := TJSONObject.Create;
        MsgObj.Add('role', 'system');
        MsgObj.Add('content', SystemPromptText);
        MessagesArr.Insert(0, MsgObj);

        // Synchronize the state snapshot with the initial system prompt
        if Assigned(FAgent.FActiveChat) then
          FAgent.FActiveChat.PromptState := FAgent.BuildSystemPromptState(SendTools);

        FAgent.LogLine('Initial system prompt created', 'system');
      end;

      // Synchronize the environment before adding the new user request
      PrepareNextRequest(False);

      // Build context for the current user message
      UserMessagePrelude := FAgent.BuildUserMessagePrelude;

      MsgObj := TJSONObject.Create;
      MsgObj.Add('role', 'user');

      // Prepend context to the current user message
      if UserMessagePrelude <> string.Empty then
        MsgStr := UserMessagePrelude + LineEnding + LineEnding + FUserText
      else
        MsgStr := FUserText;

      MsgObj.Add('content', MsgStr);
      MsgObj.Add('_current_run', True);
      MessagesArr.Add(MsgObj);
      UserMessageAdded := True;

      // Log the exact user message sent to the model
      FAgent.LogLine('User message: ' + MsgStr, 'user');
      FAgent.LogLine(Format('Streaming=%s tools: fileTools=%s exec=%s git=%s interactive=%s finish=%s web=%s',
        [BoolToStr(FAgent.FStreaming, 'on', 'off'), BoolToStr(afFileTools in FAgent.FEnabledTools, 'on', 'off'),
        BoolToStr(afExecCommand in FAgent.FEnabledTools, 'on', 'off'), BoolToStr(afGit in FAgent.FEnabledTools, 'on', 'off'),
        BoolToStr(afInteractive in FAgent.FEnabledTools, 'on', 'off'), BoolToStr((FAgent.Mode <> amPlan) and
        (afFinish in FAgent.FEnabledTools), 'on', 'off'), BoolToStr(afWebTools in FAgent.FEnabledTools, 'on', 'off')]));
      FAgent.LogLine(Format('Tools schema len=%d names=[%s]', [Length(ToolsJson), FAgent.BuildToolsNames]));

      // Planning mode uses its own request limit
      if FAgent.Mode = amPlan then
        EffectiveMaxSteps := MaxInt
      else if FAgent.MaxSteps > 0 then
        EffectiveMaxSteps := FAgent.MaxSteps
      else
        EffectiveMaxSteps := MaxInt;

      for Step := 1 to EffectiveMaxSteps do
      begin
        PlanTransition := False;

        // Check whether the context window requires continuation or summarization
        if not ContinueAfterRun and not SummarizeAfterRun and (FAgent.FContextTotal > 0) and (FAgent.FContextUsed > 0) then
        begin
          ReserveTokens := FAgent.FContextReserve;

          // A reserve larger than the context window is treated as zero
          if ReserveTokens >= FAgent.FContextTotal then
            ReserveTokens := 0;

          TriggerTokens := FAgent.FContextTotal - ReserveTokens;

          if FAgent.FContextUsed >= TriggerTokens then
          begin
            if FAgent.FContextStrategy = acsContinue then
            begin
              ContinueAfterRun := True;

              FAgent.LogLine(Format('Context continuation requested: used=%d total=%d reserve=%d',
                [FAgent.FContextUsed, FAgent.FContextTotal, ReserveTokens]));
            end
            else if (FAgent.FContextStrategy = acsSummarize) and (MessagesArr.Count > 2) then
            begin
              SummarizeAfterRun := True;

              FAgent.LogLine(Format('Context summarization requested: used=%d total=%d reserve=%d',
                [FAgent.FContextUsed, FAgent.FContextTotal, ReserveTokens]));
            end;
          end;
        end;

        // Prepare the current environment before every model request
        PrepareNextRequest;

        // Add the final context instruction after synchronizing the system prompt
        if ContinueAfterRun or SummarizeAfterRun then
        begin
          MsgObj := TJSONObject.Create;
          MsgObj.Add('role', 'user');
          MsgObj.Add('content', cAgentContextWarning);
          MessagesArr.Add(MsgObj);
        end;

        // Apply a separate request limit to planning mode
        if (FAgent.Mode = amPlan) and PlanRequestPending then
        begin
          Inc(PlanRequestCount);
          PlanRequestPending := False;

          if (FAgent.MaxPlanRequests > 0) and (PlanRequestCount > FAgent.MaxPlanRequests) then
          begin
            Reason := afrMaxSteps;
            ErrMsg := Format(rsAgentMaxPlanRequests, [FAgent.MaxPlanRequests]);
            FAgent.LogLine(ErrMsg);
            Exit;
          end;
          FAgent.LogLine(Format('Plan request #%d', [PlanRequestCount]));
        end;

        if FAgent.FCancelled then
        begin
          Reason := afrCancelled;
          Exit;
        end;

        CurrentResponseAdded := False;

        QueueRoute(aoChat, 'step ' + IntToStr(Step), Allow);
        if not Allow then
        begin
          Reason := afrError;
          ErrMsg := rsAgentChatRejected;
          Exit;
        end;

        FCurrentContent := '';

        // Collect context statistics after tool result truncation
        ContextToolBytes := 0;
        ContextThinkingBytes := 0;
        ContextMessages := MessagesArr.Count;

        for I := 0 to MessagesArr.Count - 1 do
        begin
          if MessagesArr.Items[I].JSONType <> jtObject then
            Continue;

          MsgObj := TJSONObject(MessagesArr.Items[I]);

          if MsgObj.Get('role', '') = 'tool' then
            Inc(ContextToolBytes, Length(MsgObj.Get('content', '')));

          if (MsgObj.Get('role', '') = 'assistant') and MsgObj.Get('_current_run', False) then
            Inc(ContextThinkingBytes, Length(MsgObj.Get('thinking', '')));
        end;

        ContextPercent := 0;
        if FAgent.FContextTotal > 0 then
          ContextPercent := FAgent.FContextUsed * 100 div FAgent.FContextTotal;

        // Build request using the original conversation history
        MessagesJson := BuildRequestMessagesJson(MessagesArr);

        FAgent.LogLine(Format('Context %d/%d (%d%%) | messages=%d | tool_results=%d bytes',
          [FAgent.FContextUsed, FAgent.FContextTotal, ContextPercent, ContextMessages, ContextToolBytes]));

        // Temporarily override manager timeout when agent has its own
        SavedTimeout := FAgent.OllamaManager.RequestTimeout;
        if FAgent.FRequestTimeout > 0 then
          FAgent.OllamaManager.RequestTimeout := FAgent.FRequestTimeout;
        try
          // Retry transient errors and ask the model to regenerate malformed tool calls
          for Attempt := 1 to CHAT_MAX_ATTEMPTS do
          begin
            FCurrentContent := '';
            FCurrentThinking := '';
            FFirstContentTick := 0;
            ChatStartTime := GetTickCount64;
            if FAgent.FStreaming then
              FinalJson := FAgent.OllamaManager.ChatStream(FAgent.ModelName, MessagesJson, ToolsJson,
                @HandleStreamChunk, @HandleThinkingChunk, Kind, ErrMsg, FAgent.FThinkMode)
            else
              FinalJson := FAgent.OllamaManager.ChatWithTools(FAgent.ModelName, MessagesJson, ToolsJson,
                @HandleFullContent, @HandleThinkingChunk, Kind, ErrMsg, FAgent.FThinkMode);

            // Accumulate token statistics for the current agent run
            if Kind = oekNone then
            begin
              // Count only prompt tokens added since the previous model request
              PromptDelta := FAgent.OllamaManager.LastPromptEvalCount - FAgent.FRunContextCheckpoint;
              if PromptDelta < 0 then
                PromptDelta := 0;

              if PromptDelta > 0 then
                Inc(FAgent.FRunStats.PromptTokens, QWord(PromptDelta));

              Inc(FAgent.FRunStats.EvalTokens, QWord(FAgent.OllamaManager.LastEvalCount));
              Inc(FAgent.FRunStats.PromptEvalTokens, QWord(FAgent.OllamaManager.LastPromptEvalCount));

              if FAgent.OllamaManager.LastPromptEvalCachedCount > 0 then
                Inc(FAgent.FRunStats.CachedTokens, QWord(FAgent.OllamaManager.LastPromptEvalCachedCount));

              // Timing statistics remain accumulated across the agent run
              Inc(FAgent.FRunStats.PromptMs, FAgent.OllamaManager.LastPromptEvalDuration div 1000000);
              Inc(FAgent.FRunStats.EvalMs, FAgent.OllamaManager.LastEvalDuration div 1000000);
              Inc(FAgent.FRunStats.ModelMs, FAgent.OllamaManager.LastTotalDuration div 1000000);
              Inc(FAgent.FRunStats.LoadMs, FAgent.OllamaManager.LastLoadDuration div 1000000);
            end;

            if (Kind = oekNone) or FAgent.FCancelled or (Kind = oekCancelled) then
              Break;

            // Ollama rejects malformed tool calls before they reach the client
            if (Kind = oekHttpServer) and (FCurrentContent = '') and
              (Pos('error parsing tool call', LowerCase(ErrMsg)) > 0) and (Attempt < CHAT_MAX_ATTEMPTS) then
            begin
              FAgent.LogLine('Malformed tool call rejected by Ollama, asking model to retry');
              // Append retry instructions without modifying previous messages
              MsgObj := TJSONObject.Create;
              MsgObj.Add('role', 'user');
              MsgObj.Add('content',
                'Your previous response contained a malformed tool call and could not be processed. ' +
                'Retry the same operation. Every tool call argument must contain only a valid JSON object. ' +
                'Do not append explanations or any other text to the JSON arguments.');
              MessagesArr.Add(MsgObj);
              MessagesJson := BuildRequestMessagesJson(MessagesArr);
              Continue;
            end;

            if not (Kind in [oekTimeout, oekConnection]) or (FCurrentContent <> '') or (Attempt = CHAT_MAX_ATTEMPTS) then
              Break;
            FAgent.LogLine(Format('Chat connection error, retrying (attempt %d of %d)', [Attempt + 1, CHAT_MAX_ATTEMPTS]));
            Sleep(500 * Attempt);
          end;
          ChatElapsedMs := GetTickCount64 - ChatStartTime;
        finally
          FAgent.OllamaManager.RequestTimeout := SavedTimeout;
        end;

        if FAgent.FCancelled or (Kind = oekCancelled) then
        begin
          Reason := afrCancelled;
          FAgent.LogLine('Abort: cancelled during chat');
          Exit;
        end;

        if Kind <> oekNone then
        begin
          Reason := afrError;
          if ErrMsg = string.Empty then
            ErrMsg := rsAgentLLMError;
          // HTTP 404 on chat always means the model is missing, WebStreamRequest
          // drops the body so the message is just "HTTP 404"
          if Pos('HTTP 404', ErrMsg) > 0 then
            ErrMsg := Format(rsModelUnavailable, [FAgent.ModelName, FAgent.ModelName]);
          // Add an actionable hint for the most common context error
          if Pos('context length', LowerCase(ErrMsg)) > 0 then
            ErrMsg := ErrMsg + LineEnding + rsAgentContextLengthHint;

          // Preserve all partial assistant data received before the stream failed
          if (FCurrentThinking <> string.Empty) or (FCurrentContent <> string.Empty) then
          begin
            MsgObj := TJSONObject.Create;
            MsgObj.Add('role', 'assistant');
            MsgObj.Add('content', FCurrentContent);

            if FCurrentThinking <> string.Empty then
              MsgObj.Add('thinking', FCurrentThinking);

            MsgObj.Add('_current_run', True);
            MessagesArr.Add(MsgObj);
            CurrentResponseAdded := True;

            FAgent.LogLine(Format('Preserved interrupted assistant response: content_len=%d thinking_len=%d',
              [Length(FCurrentContent), Length(FCurrentThinking)]));
          end;

          // Preserve the error so the model can understand why the response was interrupted
          MsgObj := TJSONObject.Create;
          MsgObj.Add('role', 'user');
          MsgObj.Add('content', 'The previous assistant response was interrupted by an error: ' + ErrMsg);
          MsgObj.Add('_current_run', True);
          MessagesArr.Add(MsgObj);

          FAgent.LogLine(Format('Abort: chat error kind=%d attempt=%d response_len=%d request_bytes=%d msg="%s"',
            [Ord(Kind), Attempt, Length(FinalJson), Length(MessagesJson), ErrMsg]));
          Exit;
        end;

        // Update context usage and the checkpoint after each successful request
        FAgent.FContextUsed := FAgent.OllamaManager.LastUsageTotal;
        FAgent.FRunContextCheckpoint := FAgent.FContextUsed;

        // Log prompt cache and request timing statistics
        FAgent.LogLine(Format('Ollama stats: request_bytes=%d %s', [Length(MessagesJson),
          FAgent.OllamaManager.LastRequestStats]));

        // Resolve context total from NumCtx or from loaded model info
        if FAgent.OllamaManager.NumCtx > 0 then
          FAgent.FContextTotal := FAgent.OllamaManager.NumCtx
        else
        begin
          // Try the real value first, then fall back to a safe estimate
          ResolvedCtx := FAgent.OllamaManager.GetModelContextLength(FAgent.ModelName);
          if ResolvedCtx > 0 then
            FAgent.FContextTotal := ResolvedCtx
          else if FAgent.FContextTotal = 0 then
            // Model not loaded yet, assume a common 8K window so percent is meaningful
            FAgent.FContextTotal := 8192;
          FAgent.LogLine(Format('Resolved context_length=%d for "%s"', [FAgent.FContextTotal, FAgent.ModelName]));
        end;

        // Keep the active chat counters synchronized
        if Assigned(FAgent.FActiveChat) then
        begin
          FAgent.FActiveChat.ContextUsed := FAgent.FContextUsed;
          FAgent.FActiveChat.ContextTotal := FAgent.FContextTotal;
        end;

        // Notify the host to refresh context indicators
        QueueContextUsage;

        FAgent.LogLine(Format('Chat completed | context=%d/%d', [FAgent.FContextUsed, FAgent.FContextTotal]));

        Data := nil;
        try
          try
            Data := GetJSON(FinalJson);
          except
            Data := nil;
          end;

          if (Data = nil) or (Data.JSONType <> jtObject) then
          begin
            // Log detailed response diagnostics to identify empty or malformed output
            FAgent.LogLine(Format(
              'Invalid LLM response: kind=%d final_len=%d content_len=%d thinking_len=%d request_bytes=%d tools_schema_bytes=%d streaming=%s tools=[%s] stats=[%s]',
              [Ord(Kind), Length(FinalJson), Length(FCurrentContent), Length(FCurrentThinking),
              Length(MessagesJson), Length(ToolsJson), BoolToStr(FAgent.FStreaming, 'on', 'off'),
              FAgent.BuildToolsNames, FAgent.OllamaManager.LastRequestStats]));

            if ErrMsg <> string.Empty then
              FAgent.LogLine('Stream diagnostics: ' + ErrMsg);

            if FinalJson <> string.Empty then
              FAgent.LogLine('Raw response: ' + FinalJson)
            else
              FAgent.LogLine('No final response JSON received from Ollama');

            if (FCurrentContent = string.Empty) and (FCurrentThinking = string.Empty) then
              FAgent.LogLine('No content or thinking chunks received');

            Reason := afrError;
            ErrMsg := Format(rsAgentInvalidLLMJson, [Length(FinalJson), Length(FCurrentContent), Length(FCurrentThinking)]);
            Exit;
          end;

          MessageData := TJSONObject(Data).Find('message');
          if (MessageData <> nil) and (MessageData.JSONType = jtObject) then
          begin
            MsgObj := TJSONObject(MessageData.Clone);

            // Streaming responses may contain only the final empty content chunk
            if MsgObj.Get('content', '') = '' then
              MsgObj.Strings['content'] := FCurrentContent;

            // Keep thinking with the assistant message for the current tool cycle
            if FCurrentThinking <> string.Empty then
              MsgObj.Strings['thinking'] := FCurrentThinking;

            // Mark messages created during the current run
            MsgObj.Add('_current_run', True);
            MessagesArr.Add(MsgObj);
            CurrentResponseAdded := True;
          end;

          ToolCallsArr := nil;
          ToolCallsData := nil;
          if (MessageData <> nil) and (MessageData.JSONType = jtObject) then
          begin
            ToolCallsData := TJSONObject(MessageData).Find('tool_calls');
            if (ToolCallsData <> nil) and (ToolCallsData.JSONType = jtArray) then
              ToolCallsArr := TJSONArray(ToolCallsData);
          end;

          // Never execute tools after the final context warning
          if (ToolCallsArr <> nil) and (ToolCallsArr.Count > 0) then
          begin
            if ContinueAfterRun then
            begin
              MsgObj := TJSONObject(MessagesArr.Items[MessagesArr.Count - 1]);
              MsgObj.Delete('tool_calls');

              FinalContent := MsgObj.Get('content', FCurrentContent);

              if Trim(FinalContent) = string.Empty then
              begin
                FinalContent := cAgentContextWarning;
                MsgObj.Strings['content'] := FinalContent;
              end;

              FAgent.LogLine('Ignored tool calls after the context warning');
              Reason := afrSuccess;
              Exit;
            end;

            if SummarizeAfterRun then
            begin
              FAgent.LogLine('Summarization response unexpectedly contained tool calls');
              Reason := afrError;
              ErrMsg := 'The model attempted to call tools during context summarization';
              Exit;
            end;
          end;

          // Split model time between thinking and answer generation
          ChatThinkingMs := 0;
          ChatAnswerMs := 0;

          if FAgent.FStreaming then
          begin
            if FCurrentContent <> string.Empty then
            begin
              if (FCurrentThinking <> string.Empty) and (FFirstContentTick > ChatStartTime) then
                ChatThinkingMs := FFirstContentTick - ChatStartTime;

              if ChatThinkingMs > ChatElapsedMs then
                ChatThinkingMs := ChatElapsedMs;

              ChatAnswerMs := ChatElapsedMs - ChatThinkingMs;
            end
            else if (FCurrentThinking <> string.Empty) or ((ToolCallsArr <> nil) and (ToolCallsArr.Count > 0)) then
              ChatThinkingMs := ChatElapsedMs;
          end
          else
          begin
            // Non-streaming responses do not provide separate generation timings
            if (ToolCallsArr <> nil) and (ToolCallsArr.Count > 0) then
              ChatThinkingMs := ChatElapsedMs
            else if ((MessageData <> nil) and (MessageData.JSONType = jtObject) and
              (TJSONObject(MessageData).Get('content', string.Empty) <> string.Empty)) or
              (FCurrentContent <> string.Empty) then
              ChatAnswerMs := ChatElapsedMs
            else if FCurrentThinking <> string.Empty then
              ChatThinkingMs := ChatElapsedMs;
          end;

          // Count a reasoning cycle when the model returns thinking text or tool calls
          if (FCurrentThinking <> string.Empty) or ((ToolCallsArr <> nil) and (ToolCallsArr.Count > 0)) then
          begin
            Inc(FAgent.FRunStats.ThinkingCount);
            Inc(FAgent.FRunStats.ThinkingMs, ChatThinkingMs);
          end;

          // Retry the request when the model returns an empty response, prompting it to try a different approach
          if (ToolCallsArr = nil) or (ToolCallsArr.Count = 0) then
          begin
            if (MessageData <> nil) and (MessageData.JSONType = jtObject) then
              FinalContent := TJSONObject(MessageData).Get('content', '');
            if FinalContent = '' then
              FinalContent := FCurrentContent;

            // Continuation finishes the current run and creates a new chat
            if ContinueAfterRun then
            begin
              Reason := afrSuccess;
              Exit;
            end;

            // Summarization is an intermediate step, not task completion
            if SummarizeAfterRun then
            begin
              CompactedHistory := FAgent.BuildSummarizedHistory(MessagesArr.AsJSON);

              if CompactedHistory = string.Empty then
              begin
                Reason := afrError;
                ErrMsg := 'Failed to build compact conversation history';
                FAgent.LogLine(ErrMsg);
                Exit;
              end;

              CompactedData := nil;
              try
                try
                  CompactedData := GetJSON(CompactedHistory);

                  if not (CompactedData is TJSONArray) then
                  begin
                    Reason := afrError;
                    ErrMsg := 'Compacted conversation history is not a JSON array';
                    FAgent.LogLine(ErrMsg);
                    Exit;
                  end;

                  // Replace the current messages with the compacted history
                  MessagesArr.Free;
                  MessagesArr := TJSONArray(CompactedData);
                  CompactedData := nil;
                except
                  on E: Exception do
                  begin
                    Reason := afrError;
                    ErrMsg := 'Failed to parse compacted conversation history: ' + E.Message;
                    FAgent.LogLine(ErrMsg);
                    Exit;
                  end;
                end;
              finally
                CompactedData.Free;
                CompactedData := nil;
              end;

              // Save the compacted history before continuing the current run
              FAgent.FHistory := MessagesArr.AsJSON;

              if Assigned(FAgent.FActiveChat) then
              begin
                FAgent.FActiveChat.History := FAgent.FHistory;
                FAgent.FActiveChat.ContextUsed := 0;
              end;

              FAgent.ResetUsage;
              SummarizeAfterRun := False;
              FinalContent := string.Empty;

              FAgent.LogLine('Conversation history compacted; continuing the current run');
              QueueContextUsage;
              Continue;
            end;

            if Trim(FinalContent) = '' then
            begin
              Inc(EmptyResponseRetries);
              FAgent.LogLine(Format('Empty response, retry %d of %d', [EmptyResponseRetries, MAX_EMPTY_RESPONSE_RETRIES]));

              if EmptyResponseRetries <= MAX_EMPTY_RESPONSE_RETRIES then
              begin
                MsgObj := TJSONObject.Create;
                MsgObj.Add('role', 'user');
                MsgObj.Add('content',
                  'Your previous response was completely empty. The task is not completed. ' +
                  'Review the conversation and try a different approach. ' +
                  'If a file or directory was not found, inspect other directories and search the workspace more broadly. ' +
                  'Do not repeat the same unsuccessful search.');
                MessagesArr.Add(MsgObj);
                FinalContent := '';
                Continue;
              end;

              Reason := afrError;
              ErrMsg := rsAgentEmptyResponseRetries;
              FAgent.LogLine('Abort: ' + ErrMsg);
              Exit;
            end;

            // Planning modes must create a plan before returning a final answer
            if (FAgent.Mode in [amPlan, amInterview]) and Assigned(FAgent.ActiveChat) and FAgent.ActiveChat.Plan.IsEmpty then
            begin
              MsgObj := TJSONObject.Create;
              MsgObj.Add('role', 'user');

              if FAgent.Mode = amInterview then
                MsgObj.Add('content',
                  'IMPORTANT: You have not created the interview question plan. ' +
                  'The task cannot be completed without first submitting the plan. ' +
                  'Create an ordered list of questions and call submit_plan now. ' +
                  'Do not finish the conversation or provide a final answer.')
              else
                MsgObj.Add('content',
                  'IMPORTANT: You have not created the execution plan. ' +
                  'The task cannot be completed without first submitting the plan. ' +
                  'Create the execution plan and call submit_plan now. ' +
                  'Do not finish the conversation or provide a final answer.');

              MessagesArr.Add(MsgObj);
              FinalContent := string.Empty;

              FAgent.LogLine('Plan creation required before completing the conversation');
              Continue;
            end;

            // An active interview requires ask_user instead of a plain text response
            if (FAgent.Mode = amInterview) and Assigned(FAgent.ActiveChat) and not FAgent.ActiveChat.Plan.IsEmpty then
            begin
              PlanSnapshot := FAgent.ActiveChat.Plan.ToJSON;

              if not FAgent.IsPlanStatus('completed') then
              begin
                Inc(InterviewAskRetries);

                FAgent.LogLine(Format('Interview question was not submitted through ask_user, retry %d of %d',
                  [InterviewAskRetries, MAX_INTERVIEW_ASK_RETRIES]));

                if InterviewAskRetries <= MAX_INTERVIEW_ASK_RETRIES then
                begin
                  MsgObj := TJSONObject.Create;
                  MsgObj.Add('role', 'user');
                  MsgObj.Add('content',
                    'IMPORTANT: The interview is still active. Your previous response contained a question as ordinary text, ' +
                    'but you MUST submit the current question using the ask_user tool. ' +
                    'Read the current plan step and call ask_user with that question. ' +
                    'Do not write the question as ordinary text, do not execute the task, and do not finish the conversation.');

                  MessagesArr.Add(MsgObj);
                  FinalContent := string.Empty;
                  Continue;
                end;

                Reason := afrError;
                ErrMsg := rsAgentInterviewAskRetries;
                FAgent.LogLine('Abort: ' + ErrMsg);
                Exit;
              end;
            end;

            // A plan step must be explicitly completed through complete_step
            if (FAgent.Mode = amPlan) and Assigned(FAgent.ActiveChat) and not FAgent.ActiveChat.Plan.IsEmpty then
            begin
              PlanSnapshot := FAgent.ActiveChat.Plan.ToJSON;

              if FAgent.IsPlanStatus('in_progress') then
              begin
                Inc(PlanCompletionRetries);

                FAgent.LogLine(Format('Plan step was not completed, retry %d of %d',
                  [PlanCompletionRetries, MAX_PLAN_COMPLETION_RETRIES]));

                if PlanCompletionRetries <= MAX_PLAN_COMPLETION_RETRIES then
                begin
                  MsgObj := TJSONObject.Create;
                  MsgObj.Add('role', 'user');
                  MsgObj.Add('content',
                    'IMPORTANT: Your previous response did not complete the current plan step. ' +
                    'The step is still in_progress. Your work is not accepted as completed yet. ' +
                    'Review the result you have already produced. If the step is actually complete, ' +
                    'you MUST now call complete_step with the exact current step ID and its result. ' +
                    'Do not repeat completed work and do not start the next step. ' +
                    'If the step is not complete, continue working on it.');
                  MessagesArr.Add(MsgObj);

                  FinalContent := string.Empty;
                  Continue;
                end;

                Reason := afrError;
                ErrMsg := rsAgentPlanCompletionRetries;
                FAgent.LogLine('Abort: ' + ErrMsg);
                Exit;
              end;
            end;

            // Content is already emitted by ChatStream or ChatWithTools callbacks
            Inc(FAgent.FRunStats.AnswerCount);
            Inc(FAgent.FRunStats.AnswerMs, ChatAnswerMs);

            FAgent.LogLine(Format('Finished: content_len=%d tool_calls=0', [Length(FinalContent)]));
            Reason := afrSuccess;
            Exit;
          end;

          // Parse all tool calls first so they can be emitted and run as a batch
          ToolCount := ToolCallsArr.Count;
          SetLength(ToolNames, ToolCount);
          SetLength(ToolArgArr, ToolCount);
          SetLength(ToolAllowArr, ToolCount);
          SetLength(ToolResultArr, ToolCount);
          SetLength(ToolPreviewArr, ToolCount);
          AllParallelSafe := FAgent.FParallelToolExecution and (ToolCount > 1);
          ToolBatchNames := string.Empty;
          for ToolIdx := 0 to ToolCount - 1 do
          begin
            ToolNames[ToolIdx] := '';
            ToolArgArr[ToolIdx] := '{}';
            ToolAllowArr[ToolIdx] := False;
            ToolResultArr[ToolIdx] := '';
            ToolPreviewArr[ToolIdx] := string.Empty;

            ToolCallObj := ToolCallsArr.Objects[ToolIdx];
            if ToolCallObj = nil then
            begin
              AllParallelSafe := False;
              Continue;
            end;

            FuncData := ToolCallObj.Find('function');
            if (FuncData = nil) or (FuncData.JSONType <> jtObject) then
            begin
              AllParallelSafe := False;
              Continue;
            end;
            FuncObj := TJSONObject(FuncData);

            ToolNames[ToolIdx] := FuncObj.Get('name', '');
            ToolNames[ToolIdx] := FAgent.ResolveToolName(ToolNames[ToolIdx]);

            if ToolBatchNames <> string.Empty then
              ToolBatchNames := ToolBatchNames + ', ';
            ToolBatchNames := ToolBatchNames + ToolNames[ToolIdx];

            ArgsData := FuncObj.Find('arguments');
            if ArgsData = nil then
              ToolArgArr[ToolIdx] := '{}'
            else if ArgsData.JSONType = jtString then
              ToolArgArr[ToolIdx] := TJSONString(ArgsData).AsString
            else
              ToolArgArr[ToolIdx] := ArgsData.AsJSON;

            FAgent.LogLine(ToolNames[ToolIdx] + ' arguments: ' + ToolArgArr[ToolIdx], 'tool');

            // Finish and non-safe tools break the parallel batch
            if (ToolNames[ToolIdx] = 'finish') or not IsParallelSafeTool(ToolNames[ToolIdx]) then
              AllParallelSafe := False;
          end;

          //jcf:format=off
          FAgent.LogLine(Format('Batch received: count=%d [%s], parallel_safe=%s',
            [ToolCount, ToolBatchNames, BoolToStr(AllParallelSafe, 'yes', 'no')]), 'tool');
          //jcf:format=on

          // Execute: parallel for safe batches, sequential otherwise
          if AllParallelSafe then
          begin
            // Check host permissions before starting worker threads
            for ToolIdx := 0 to ToolCount - 1 do
            begin
              if ToolNames[ToolIdx] = string.Empty then
                Continue;

              QueueRoute(aoToolCall, ToolNames[ToolIdx] + ' ' + ToolArgArr[ToolIdx], Allow);
              ToolAllowArr[ToolIdx] := Allow;
            end;

            if FAgent.FCancelled then
            begin
              Reason := afrCancelled;
              Exit;
            end;
            FAgent.LogLine(Format('Running %d tools in parallel', [ToolCount]), 'tool');
            Threads := TList.Create;
            try
              // Create worker threads for allowed and valid calls
              for ToolIdx := 0 to ToolCount - 1 do
              begin
                if ToolNames[ToolIdx] = '' then
                  Continue;
                if not ToolAllowArr[ToolIdx] then
                begin
                  ToolResultArr[ToolIdx] := '{"error": "denied by host"}';
                  Continue;
                end;
                Threads.Add(TToolExecThread.Create(FAgent, ToolNames[ToolIdx], ToolArgArr[ToolIdx]));
              end;
              for ToolIdx := 0 to Threads.Count - 1 do
              begin
                TToolExecThread(Threads[ToolIdx]).WaitFor;
                Inc(FAgent.FRunStats.ToolCount);
                Inc(FAgent.FRunStats.ToolMs, TToolExecThread(Threads[ToolIdx]).ElapsedMs);
              end;

              // Collect results in original order
              CollectIdx := 0;
              for ToolIdx := 0 to ToolCount - 1 do
              begin
                if ToolNames[ToolIdx] = '' then
                  Continue;
                if ToolAllowArr[ToolIdx] then
                begin
                  ToolResultArr[ToolIdx] := TToolExecThread(Threads[CollectIdx]).ToolResult;
                  ToolPreviewArr[ToolIdx] := TToolExecThread(Threads[CollectIdx]).ToolPreview;
                  Inc(CollectIdx);
                end;
              end;
            finally
              // Free worker objects even when an exception interrupted the batch
              for ToolIdx := 0 to Threads.Count - 1 do
                TToolExecThread(Threads[ToolIdx]).Free;
              Threads.Free;
            end;
          end
          else
          begin
            PlanTransition := False;
            PlanEventOperation := string.Empty;
            PlanCompletedStepID := string.Empty;

            for ToolIdx := 0 to ToolCount - 1 do
            begin
              if FAgent.FCancelled then
              begin
                Reason := afrCancelled;
                Exit;
              end;

              if ToolNames[ToolIdx] = string.Empty then
                Continue;

              // Emit the header immediately before processing this tool
              QueueToolCall(ToolNames[ToolIdx], ToolArgArr[ToolIdx], ToolIdx + 1, ToolCount);

              // Check host permission immediately before executing the tool
              QueueRoute(aoToolCall, ToolNames[ToolIdx] + ' ' + ToolArgArr[ToolIdx], Allow);
              ToolAllowArr[ToolIdx] := Allow;

              // Do not execute calls after a successful plan transition
              if PlanTransition then
              begin
                ToolResultArr[ToolIdx] :=
                  '{"error":"skipped because the plan state changed; wait for the next request"}';
                EmitToolResult(ToolIdx);
                Continue;
              end;

              if not ToolAllowArr[ToolIdx] then
              begin
                ToolResultArr[ToolIdx] := '{"error": "denied by host"}';
                EmitToolResult(ToolIdx);
                Continue;
              end;

              // Finish tool only signals completion, the answer is in streamed content
              if (ToolNames[ToolIdx] = 'finish') and (afFinish in FAgent.GetEffectiveFeatures) then
              begin
                FinalContent := FCurrentContent;
                FAgent.LogLine('Finished: explicit finish tool called');
                Reason := afrSuccess;
                Exit;
              end;

              // Do not execute calls that follow a successful plan transition
              if PlanTransition then
              begin
                ToolResultArr[ToolIdx] :=
                  '{"deferred":true,"message":"The plan has changed. This call was not executed and must be reconsidered in the next request."}';
                EmitToolResult(ToolIdx);
                Continue;
              end;

              ChatStartTime := GetTickCount64;
              ToolResultArr[ToolIdx] := FAgent.DispatchToolWithPreview(ToolNames[ToolIdx], ToolArgArr[ToolIdx],
                ToolPreviewArr[ToolIdx]);
              Inc(FAgent.FRunStats.ToolCount);
              Inc(FAgent.FRunStats.ToolMs, GetTickCount64 - ChatStartTime);

              // Automatically complete the interview step after receiving the user's answer
              if (FAgent.Mode = amInterview) and (ToolNames[ToolIdx] = 'ask_user') then
              begin
                InterviewError := string.Empty;

                if CompleteInterviewStep(ToolResultArr[ToolIdx], InterviewStepID, InterviewError) then
                begin
                  InterviewAskRetries := 0;
                  PlanTransition := True;
                  PlanRequestPending := True;
                  PlanEventOperation := 'complete_step';
                  PlanCompletedStepID := InterviewStepID;

                  FAgent.LogLine('Interview answer accepted, completed step "' + InterviewStepID + '"');
                end
                else if InterviewError <> string.Empty then
                begin
                  FAgent.LogLine('Interview step completion failed: ' + InterviewError, 'error');

                  // Preserve the answer and explain why the plan did not advance
                  PlanResultData := nil;
                  try
                    PlanResultData := GetJSON(ToolResultArr[ToolIdx]);

                    if PlanResultData is TJSONObject then
                    begin
                      TJSONObject(PlanResultData).Add('completion_error', InterviewError);
                      ToolResultArr[ToolIdx] := PlanResultData.AsJSON;
                    end;
                  except
                    ; // Preserve the original tool result
                  end;
                  PlanResultData.Free;
                end;
              end;

              // A successful plan operation starts a new model request
              if (ToolNames[ToolIdx] = 'submit_plan') or (ToolNames[ToolIdx] = 'update_plan') or
                (ToolNames[ToolIdx] = 'complete_step') then
              begin
                PlanTransition := Pos('"ok":true', ToolResultArr[ToolIdx]) > 0;

                if PlanTransition then
                begin
                  // Count the next planning phase, not ordinary tool calls
                  PlanRequestPending := True;
                  PlanEventOperation := ToolNames[ToolIdx];

                  if ToolNames[ToolIdx] = 'complete_step' then
                  begin
                    PlanResultData := nil;
                    try
                      PlanResultData := GetJSON(ToolResultArr[ToolIdx]);
                      if PlanResultData.JSONType = jtObject then
                        PlanCompletedStepID := TJSONObject(PlanResultData).Get('completed_step', string.Empty);
                    except
                      PlanCompletedStepID := string.Empty;
                    end;
                    PlanResultData.Free;
                  end;
                end;
              end;

              // Emit this result before starting the next tool
              EmitToolResult(ToolIdx);
            end;
          end;

          // Emit parallel results with their headers in original order
          if AllParallelSafe then
            for ToolIdx := 0 to ToolCount - 1 do
            begin
              if ToolNames[ToolIdx] = string.Empty then
                Continue;

              QueueToolCall(ToolNames[ToolIdx], ToolArgArr[ToolIdx], ToolIdx + 1, ToolCount);
              EmitToolResult(ToolIdx);
            end;

          // Start a fresh model request with the updated authoritative plan
          if PlanTransition then
          begin
            PlanCompletionRetries := 0;

            if Assigned(FAgent.ActiveChat) then
            begin
              PlanSnapshot := FAgent.ActiveChat.Plan.ToJSON;
              PlanCompleted := FAgent.IsPlanStatus('completed');

              // Notify the host only after a successful plan transition
              QueuePlan(PlanEventOperation, PlanSnapshot, PlanCompletedStepID, PlanCompleted);
            end;

            // Refresh the environment before providing the next planning task
            PrepareNextRequest;

            // Provide the new current task only after a successful plan transition
            UserMessagePrelude := FAgent.BuildUserMessagePrelude(False);

            if UserMessagePrelude <> string.Empty then
            begin
              MsgObj := TJSONObject.Create;
              MsgObj.Add('role', 'user');
              MsgObj.Add('content', UserMessagePrelude);
              MsgObj.Add('_current_run', True);
              MessagesArr.Add(MsgObj);

              FAgent.LogLine('User planning instruction: ' + UserMessagePrelude, 'user');
            end;

            FAgent.LogLine('Plan transition accepted, starting next request');
            Continue;
          end;
        finally
          Data.Free;
        end;
      end;

      Reason := afrMaxSteps;
    except
      on E: Exception do
      begin
        Reason := afrError;
        ErrMsg := E.Message;
        FAgent.LogLine(Format('Exception %s: %s', [E.ClassName, E.Message]));
      end;
    end;
  finally
    // Store the total duration of the agent run
    FAgent.FRunStats.TotalMs := GetTickCount64 - FAgent.FRunStartTick;

    // Use the current partial response when the request was cancelled
    if Reason = afrCancelled then
      FinalContent := FCurrentContent
    else if FinalContent = '' then
      FinalContent := FCurrentContent;

    FAgent.FFinalAnswer := FinalContent;
    try
      // Resolve orphaned tool calls for both cancelled and error paths,
      // otherwise the next run sends assistant tool_calls without replies
      if (Reason = afrCancelled) or (Reason = afrError) then
      begin
        if (MessagesArr.Count > 0) and (MessagesArr.Items[MessagesArr.Count - 1].JSONType = jtObject) then
        begin
          Data := TJSONObject(MessagesArr.Items[MessagesArr.Count - 1]).Find('tool_calls');
          if (Data <> nil) and (Data.JSONType = jtArray) then
          begin
            for I := 0 to TJSONArray(Data).Count - 1 do
            begin
              MsgObj := TJSONObject.Create;
              MsgObj.Add('role', 'tool');
              if Reason = afrCancelled then
                MsgObj.Add('content', '{"error": "cancelled by user before execution"}')
              else
                MsgObj.Add('content', '{"error": "aborted by error before execution"}');
              MessagesArr.Add(MsgObj);
            end;
          end;
          // Do not free Data, it is owned by the parent message object
          Data := nil;
        end;
      end;

      // Close a cancelled turn with partial content and a cancel marker
      if Reason = afrCancelled then
      begin
        MsgObj := TJSONObject.Create;
        MsgObj.Add('role', 'assistant');

        if CurrentResponseAdded then
          MsgObj.Add('content', '[cancelled by user]')
        else if FinalContent <> '' then
          MsgObj.Add('content', FinalContent + #10#10 + '[cancelled by user, partial answer above may be incomplete]')
        else
          MsgObj.Add('content', '[cancelled by user before any answer was produced]');

        // Append the cancellation message after all tool results
        MessagesArr.Add(MsgObj);
      end;

      // Preserve the user request if execution failed before it was added
      if not UserMessageAdded then
      begin
        // Restore previous history when it is normally sent to the model
        if FAgent.FHistory <> string.Empty then
        begin
          Data := nil;
          try
            try
              Data := GetJSON(FAgent.FHistory);
              if (Data <> nil) and (Data.JSONType = jtArray) then
                for I := 0 to TJSONArray(Data).Count - 1 do
                  MessagesArr.Add(TJSONArray(Data).Items[I].Clone);
            except
              ; // Ignore invalid stored history
            end;
          finally
            Data.Free;
          end;
        end;

        MsgObj := TJSONObject.Create;
        MsgObj.Add('role', 'user');
        if UserMessagePrelude <> string.Empty then
          MsgObj.Add('content', UserMessagePrelude + LineEnding + LineEnding + FUserText)
        else
          MsgObj.Add('content', FUserText);
        MessagesArr.Add(MsgObj);
      end;

      // Remove temporary plan state messages before saving history
      for I := MessagesArr.Count - 1 downto 0 do
        if (MessagesArr.Items[I].JSONType = jtObject) and TJSONObject(MessagesArr.Items[I]).Get('_plan_state', False) then
          MessagesArr.Delete(I);

      // Remove internal run markers but keep thinking in chat history
      for I := 0 to MessagesArr.Count - 1 do
        if MessagesArr.Items[I].JSONType = jtObject then
          TJSONObject(MessagesArr.Items[I]).Delete('_current_run');

      if FAgent.KeepHistory then
        FAgent.FHistory := MessagesArr.AsJSON
      else
      begin
        // Keep only user messages and final assistant answers between runs
        FilterHistoryToChat(MessagesArr);
        FAgent.FHistory := MessagesArr.AsJSON;
      end;

      if Assigned(FAgent.FActiveChat) then
      begin
        FAgent.FActiveChat.History := FAgent.FHistory;
        FAgent.FActiveChat.ContextUsed := FAgent.FContextUsed;
        FAgent.FActiveChat.ContextTotal := FAgent.FContextTotal;
      end;
    except
      ; // Ignore history save errors
    end;
    // Prepare the continuation snapshot before finishing the current run
    if ContinueAfterRun and Assigned(FAgent.FActiveChat) then
    begin
      ContinuationCall := TContinuationCall.Create;
      ContinuationCall.Agent := FAgent;
      ContinuationCall.SourceName := FAgent.FActiveChat.Name;
      ContinuationCall.WorkingDirectory := FAgent.FActiveChat.WorkingDirectory;
      ContinuationCall.ChatPrompt := FAgent.FActiveChat.ChatPrompt;
      ContinuationCall.PromptDraft := FAgent.FActiveChat.PromptDraft;
      ContinuationCall.Mode := FAgent.FActiveChat.Mode;
      ContinuationCall.History := FAgent.BuildContinuationHistory(FAgent.FHistory);
      ContinuationCall.PlanJson := FAgent.FActiveChat.Plan.ToJSON;
    end;

    MessagesArr.Free;
    QueueFinish(Reason, FAgent.FFinalAnswer, ErrMsg);

    // Consume the prelude so it is not reused by the next run
    FAgent.FContextPrelude := '';

    // Keep the main thread processing synchronization until continuation starts
    if Assigned(ContinuationCall) then
    begin
      TThread.Synchronize(nil, @ContinuationCall.Invoke);
      ContinuationCall := nil;
    end
    else
      FAgent.FDone := True;
  end;
end;

{%EndRegion}

{%Region -fold TCustomOllamaAgent }

constructor TCustomOllamaAgent.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAppName := string.Empty;
  FSettingsLoaded := False;
  FSaveConfig := True;
  FModelName := '';
  FSystemPrompt := '';
  FMaxSteps := 20;
  FMaxPlanRequests := 100;
  FRequestTimeout := 0;
  FEnabledTools := [afFileTools];
  FDisabledFeatures := [];
  FDisabledTools := TStringList.Create;
  FDisabledTools.CaseSensitive := False;
  FStreaming := True;
  FThinkMode := otmDefault;
  FRootPath := '';
  FKeepHistory := True;
  FIncludeLocalDateTime := True;
  FHistory := '';
  FChats := TList.Create;
  FActiveChat := nil;
  FNextChatID := 0;
  FDone := True;
  FCancelled := False;
  FFinalAnswer := '';
  FRunStats := Default(TAgentRunStats);
  FLog := False;
  FLogToolResult := True;
  FOnLog := nil;
  FContextUsed := 0;
  FContextTotal := 0;
  FContextStrategy := acsContinue;
  FContextReserve := 5000;
  FOnAskUser := nil;
  {$IFDEF WINDOWS}
  FExecShellInfo := 'cmd.exe';
  {$ELSE}
  FExecShellInfo := '/bin/bash';
  {$ENDIF}
  FExecCommandTimeout := 30000;
  FMaxToolOutputBytes := 65536;
  FPreviewLimit := 320;
  FParallelToolExecution := False;
  FLoadAgentsMd := True;
  FAgentsFileName := 'AGENTS.md';
  FAllowAccessToSystem := True;
  FBlockSensitiveFiles := True;
  FToolPathAliases := TStringList.Create;
  FToolPathAliases.CaseSensitive := False;
  FCapabilitiesCache := TStringList.Create;
  FCapabilitiesCache.NameValueSeparator := '=';
  FTools := TAgentTools.Create(Self);
  FToolExecutor := TAgentToolExecutor.Create;
  FWebOptions := TAgentWebOptions.Create;
  FWebOptions.OnChange := @OptionsChanged;
  FSkillsOptions := TAgentSkillsOptions.Create;
  FSkillsOptions.OnChange := @OptionsChanged;
  FSkillsManager := TAgentSkillsManager.Create;
  NewChat;
end;

destructor TCustomOllamaAgent.Destroy;
begin
  // Wait for any running thread to finish
  while not FDone do
    CheckSynchronize(50);
  // Drain any queued events so they do not fire after Free
  CheckSynchronize(0);

  // Save the active project before destroying the agent
  if not FDisableChatAutoSave and (FProjectName <> string.Empty) then
    SaveProjectData;

  if FSettingsLoaded then
    SaveConfiguration;

  FCapabilitiesCache.Free;
  FDisabledTools.Free;
  FToolPathAliases.Free;
  FSkillsManager.Free;
  FSkillsOptions.Free;
  FWebOptions.Free;
  FToolExecutor.Free;
  FTools.Free;
  while FChats.Count > 0 do
  begin
    TAgentChat(FChats[FChats.Count - 1]).Free;
    FChats.Delete(FChats.Count - 1);
  end;
  FChats.Free;
  inherited Destroy;
end;

procedure TCustomOllamaAgent.SetOllamaManager(const AValue: TOllamaManager);
begin
  if FOllamaManager = AValue then
    Exit;
  if Assigned(FOllamaManager) then
    FOllamaManager.RemoveFreeNotification(Self);
  FOllamaManager := AValue;
  if Assigned(FOllamaManager) then
    FOllamaManager.FreeNotification(Self);
end;

procedure TCustomOllamaAgent.SetTools(const AValue: TAgentTools);
begin
  FTools.Assign(AValue);
end;

procedure TCustomOllamaAgent.SetToolPathAliases(const AValue: TStringList);
begin
  if AValue <> nil then
    FToolPathAliases.Assign(AValue);
end;

procedure TCustomOllamaAgent.SetWebOptions(const AValue: TAgentWebOptions);
begin
  FWebOptions.Assign(AValue);
end;

procedure TCustomOllamaAgent.SetSkillsOptions(const AValue: TAgentSkillsOptions);
begin
  if AValue = nil then
    Exit;

  FSkillsOptions.Assign(AValue);
  FSkillsManager.Options.Assign(AValue);
end;

procedure TCustomOllamaAgent.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FOllamaManager) then
    FOllamaManager := nil;
end;

function TCustomOllamaAgent.GetEffectiveRootPath: string;
begin
  if FRootPath <> string.Empty then
    Result := ExpandFileName(FRootPath)
  else
    Result := GetCurrentDir;
end;

function TCustomOllamaAgent.GetRootPath: string;
begin
  Result := FRootPath;
end;

procedure TCustomOllamaAgent.SetRootPath(const AValue: string);
begin
  if FRootPath = AValue then
    Exit;

  FRootPath := AValue;

  // Keep the active chat working directory in sync
  if Assigned(FActiveChat) then
    FActiveChat.WorkingDirectory := AValue;
end;

function TCustomOllamaAgent.SaveConfiguration: boolean;
begin
  Result := SaveAgentSettings(Self);
end;

function TCustomOllamaAgent.LoadConfiguration: boolean;
begin
  BeginSettingsUpdate;
  try
    Result := LoadAgentSettings(Self);
  finally
    EndSettingsUpdate;
    FSettingsLoaded := True;
  end;
end;

procedure TCustomOllamaAgent.BeginSettingsUpdate;
begin
  Inc(FSettingsUpdateCount);
end;

procedure TCustomOllamaAgent.EndSettingsUpdate;
begin
  if FSettingsUpdateCount > 0 then
    Dec(FSettingsUpdateCount);
end;

procedure TCustomOllamaAgent.DoSettingsChanged;
begin
  if FSettingsUpdateCount > 0 then
    Exit;

  if FSaveConfig and FSettingsLoaded then
    SaveConfiguration;

  if Assigned(FOnSettingsChanged) then
  try
    FOnSettingsChanged(Self);
  except
    ; // Ignore user handler exceptions
  end;
end;

function TCustomOllamaAgent.BuildSkillsCatalog: string;
begin
  Result := FSkillsManager.Catalog;
end;

function TCustomOllamaAgent.GetSkill(const AName, AResource: string; out AContent, AError: string): boolean;
begin
  Result := FSkillsManager.GetSkill(AName, AResource, AContent, AError);
end;

function TCustomOllamaAgent.CreateSkill(const AName: string; out AError: string): boolean;
begin
  Result := FSkillsManager.CreateSkill(AName, AError);
end;

function TCustomOllamaAgent.SetSkill(const AName, AContent: string; out AError: string): boolean;
begin
  Result := FSkillsManager.SetSkill(AName, AContent, AError);
end;

function TCustomOllamaAgent.RemoveSkill(const AName: string; out AError: string): boolean;
begin
  Result := FSkillsManager.RemoveSkill(AName, AError);
end;

function TCustomOllamaAgent.SearchSkills(const AQuery: string; out AError: string): string;
begin
  Result := FSkillsManager.Search(AQuery, AError);
end;

function TCustomOllamaAgent.FetchSkill(const AID: string; out AError: string): string;
begin
  Result := FSkillsManager.Fetch(AID, AError);
end;

function TCustomOllamaAgent.GetHistory: string;
begin
  if Assigned(FActiveChat) then
    Result := FActiveChat.History
  else
    Result := FHistory;
end;

procedure TCustomOllamaAgent.SetHistory(const AValue: string);
begin
  FHistory := AValue;
  if Assigned(FActiveChat) then
  begin
    FActiveChat.History := AValue;
    FActiveChat.PromptState := string.Empty;
  end;
end;

function TCustomOllamaAgent.GetChatCount: integer;
begin
  Result := FChats.Count;
end;

function TCustomOllamaAgent.GetChat(AIndex: integer): TAgentChat;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < FChats.Count) then
    Result := TAgentChat(FChats[AIndex]);
end;

function TCustomOllamaAgent.GetChatIndexByID(AID: integer): integer;
var
  I: integer;
begin
  Result := -1;
  for I := 0 to FChats.Count - 1 do
    if TAgentChat(FChats[I]).ID = AID then
      Exit(I);
end;

function TCustomOllamaAgent.NewChat(const AName: string): TAgentChat;
var
  ChatName: string;
  ProjectChatCount: integer;
  ActiveIndex: integer;
  I: integer;
begin
  Result := nil;
  if not FDone then
    Exit;

  Inc(FNextChatID);
  ChatName := AName;

  if ChatName = string.Empty then
  begin
    ProjectChatCount := 0;

    // Count chats belonging to the current project directory
    for I := 0 to FChats.Count - 1 do
      if ExcludeTrailingPathDelimiter(ExpandFileName(TAgentChat(FChats[I]).WorkingDirectory)) =
        ExcludeTrailingPathDelimiter(ExpandFileName(FRootPath)) then
        Inc(ProjectChatCount);

    ChatName := 'Chat' + IntToStr(ProjectChatCount + 1);
  end;

  // Save context counters of the previous chat
  if Assigned(FActiveChat) then
  begin
    FActiveChat.ContextUsed := FContextUsed;
    FActiveChat.ContextTotal := FContextTotal;
  end;

  Result := TAgentChat.Create(FNextChatID, ChatName);
  Result.Mode := Mode;
  Result.WorkingDirectory := FRootPath;
  Result.MarkSessionActive;
  Result.ContextTotal := FContextTotal;

  // Insert the new chat immediately after the active chat
  ActiveIndex := FChats.IndexOf(FActiveChat);
  if ActiveIndex >= 0 then
    FChats.Insert(ActiveIndex + 1, Result)
  else
    FChats.Add(Result);

  FActiveChat := Result;
  FHistory := Result.History;
  FContextUsed := Result.ContextUsed;
  FContextTotal := Result.ContextTotal;

  // Initialize context limit for the new chat
  RefreshContextInfo(False);
end;

function TCustomOllamaAgent.SwitchChat(ADelta: integer; AAllowArchived: boolean): boolean;
var
  CurrentIndex, TargetIndex, Direction: integer;
begin
  Result := False;
  if not FDone or (ADelta = 0) or not Assigned(FActiveChat) then
    Exit;

  CurrentIndex := FChats.IndexOf(FActiveChat);
  if CurrentIndex < 0 then
    Exit;

  // Calculate the exact target position
  TargetIndex := CurrentIndex + ADelta;
  if (TargetIndex < 0) or (TargetIndex >= FChats.Count) then
    Exit;

  // Skip archived chats when they are not allowed
  if not AAllowArchived then
  begin
    if ADelta < 0 then
      Direction := -1
    else
      Direction := 1;

    while TAgentChat(FChats[TargetIndex]).Archive do
    begin
      Inc(TargetIndex, Direction);

      if (TargetIndex < 0) or (TargetIndex >= FChats.Count) then
        Exit;
    end;
  end;

  // Save the current chat state before switching
  FActiveChat.ContextUsed := FContextUsed;
  FActiveChat.ContextTotal := FContextTotal;

  FActiveChat := TAgentChat(FChats[TargetIndex]);
  FHistory := FActiveChat.History;
  FContextUsed := FActiveChat.ContextUsed;
  FContextTotal := FActiveChat.ContextTotal;

  // Restore the selected chat working directory
  if FActiveChat.WorkingDirectory <> string.Empty then
    RootPath := FActiveChat.WorkingDirectory
  else
    FActiveChat.WorkingDirectory := FRootPath;

  Result := True;
end;

function TCustomOllamaAgent.SwitchProject(ADelta: integer): boolean;
var
  Projects: TStringList;
  SearchRec: TSearchRec;
  ProjectDir: string;
  FindResult, CurrentIndex, TargetIndex: integer;
begin
  Result := False;

  if not FDone or (ADelta = 0) or (Trim(FAppName) = string.Empty) then
    Exit;

  Projects := TStringList.Create;
  try
    Projects.CaseSensitive := False;

    FindResult := FindFirst(IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + '*', faDirectory, SearchRec);

    if FindResult = 0 then
    try
      repeat
        if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
          Continue;

        ProjectDir := IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + SearchRec.Name + PathDelim + 'project.json';

        if FileExists(ProjectDir) then
          Projects.Add(SearchRec.Name);
      until FindNext(SearchRec) <> 0;
    finally
      FindClose(SearchRec);
    end;

    CurrentIndex := Projects.IndexOf(FProjectName);
    if (CurrentIndex < 0) or (Projects.Count < 2) then
      Exit;

    TargetIndex := (CurrentIndex + ADelta) mod Projects.Count;
    if TargetIndex < 0 then
      Inc(TargetIndex, Projects.Count);

    if not SaveProjectData then
      Exit;

    if not LoadProjectData(Projects[TargetIndex]) then
      Exit;

    DoSettingsChanged;
    Result := True;
  finally
    Projects.Free;
  end;
end;

function TCustomOllamaAgent.MoveActiveChat(ADelta: integer): boolean;
var
  CurrentIndex, TargetIndex: integer;
begin
  Result := False;
  if not FDone or (ADelta = 0) or not Assigned(FActiveChat) then
    Exit;

  CurrentIndex := FChats.IndexOf(FActiveChat);
  if CurrentIndex < 0 then
    Exit;

  TargetIndex := CurrentIndex + ADelta;
  if (TargetIndex < 0) or (TargetIndex >= FChats.Count) then
    Exit;

  // Save the active chat context before moving it
  FActiveChat.ContextUsed := FContextUsed;
  FActiveChat.ContextTotal := FContextTotal;

  FChats.Move(CurrentIndex, TargetIndex);
  Result := True;
end;

function TCustomOllamaAgent.DeleteActiveChat: boolean;
var
  CurrentIndex, TargetIndex: integer;
  Chat: TAgentChat;
begin
  Result := False;
  if not FDone or not Assigned(FActiveChat) then
    Exit;

  CurrentIndex := FChats.IndexOf(FActiveChat);
  if CurrentIndex < 0 then
    Exit;

  // Save the current chat state before deleting it
  FActiveChat.ContextUsed := FContextUsed;
  FActiveChat.ContextTotal := FContextTotal;

  Chat := FActiveChat;
  FChats.Delete(CurrentIndex);
  FActiveChat := nil;
  Chat.Free;

  // Find the next non-archived chat
  TargetIndex := -1;
  for CurrentIndex := CurrentIndex to FChats.Count - 1 do
    if not TAgentChat(FChats[CurrentIndex]).Archive then
    begin
      TargetIndex := CurrentIndex;
      Break;
    end;

  // Search backwards if there is no next non-archived chat
  if TargetIndex < 0 then
    for CurrentIndex := FChats.Count - 1 downto 0 do
      if not TAgentChat(FChats[CurrentIndex]).Archive then
      begin
        TargetIndex := CurrentIndex;
        Break;
      end;

  // Create a new chat if only archived chats remain
  if TargetIndex < 0 then
  begin
    FHistory := string.Empty;
    FContextUsed := 0;
    FContextTotal := 0;
    Result := Assigned(NewChat);
    Exit;
  end;

  FActiveChat := TAgentChat(FChats[TargetIndex]);
  FHistory := FActiveChat.History;
  FContextUsed := FActiveChat.ContextUsed;
  FContextTotal := FActiveChat.ContextTotal;

  // Restore the selected chat working directory
  if FActiveChat.WorkingDirectory <> string.Empty then
    RootPath := FActiveChat.WorkingDirectory
  else
    FActiveChat.WorkingDirectory := FRootPath;

  Result := True;
end;

function TCustomOllamaAgent.DeleteChat(const AName: string): boolean;
var
  I: integer;
  Chat: TAgentChat;
begin
  Result := False;

  if not FDone or (Trim(AName) = string.Empty) then
    Exit;

  for I := 0 to FChats.Count - 1 do
  begin
    Chat := TAgentChat(FChats[I]);

    if not SameText(Chat.Name, Trim(AName)) then
      Continue;

    // Use the existing deletion logic for the active chat
    if Chat = FActiveChat then
      Result := DeleteActiveChat
    else
    begin
      FChats.Delete(I);
      Chat.Free;
      Result := True;
    end;

    Exit;
  end;
end;

procedure TCustomOllamaAgent.ClearChats;
var
  I: integer;
begin
  if not FDone then
    Exit;

  // Release all chat objects
  for I := 0 to FChats.Count - 1 do
    TAgentChat(FChats[I]).Free;

  FChats.Clear;
  FActiveChat := nil;
  FNextChatID := 0;
  FHistory := string.Empty;
  FContextUsed := 0;
  FContextTotal := 0;
  FFinalAnswer := string.Empty;
end;

function TCustomOllamaAgent.SaveChatsToFile(const AFileName: string): boolean;
var
  Root, ChatObj: TJSONObject;
  ChatsArray, HistoryArray, ShellArray, OutputMarksArray: TJSONArray;
  MarkObj: TJSONObject;
  Mark: TTerminalOutputMark;
  Chat: TAgentChat;
  I, J: integer;
  Data: TStringList;
begin
  Result := False;
  if Trim(AFileName) = string.Empty then
    Exit;

  Root := TJSONObject.Create;
  try
    Root.Add('version', 1);
    if Assigned(FActiveChat) then
      Root.Add('active_chat_id', FActiveChat.ID)
    else
      Root.Add('active_chat_id', 0);

    ChatsArray := TJSONArray.Create;
    Root.Add('chats', ChatsArray);

    for I := 0 to FChats.Count - 1 do
    begin
      Chat := TAgentChat(FChats[I]);
      ChatObj := TJSONObject.Create;
      ChatObj.Add('id', Chat.ID);
      ChatObj.Add('name', Chat.Name);
      ChatObj.Add('archive', Ord(Chat.Archive));
      ChatObj.Add('working_directory', Chat.WorkingDirectory);
      ChatObj.Add('prompt_state', Chat.PromptState);
      ChatObj.Add('history', HistoryToJSONData(Chat.History));
      ChatObj.Add('chat_prompt', Chat.ChatPrompt);
      ChatObj.Add('mode', AgentModeToString(Chat.Mode));
      if not Chat.Plan.IsEmpty then
        ChatObj.Add('plan', GetJSON(Chat.Plan.ToJSON));
      ChatObj.Add('context_used', Chat.ContextUsed);
      ChatObj.Add('context_total', Chat.ContextTotal);
      ChatObj.Add('terminal_output', Chat.TerminalOutput);

      HistoryArray := TJSONArray.Create;
      for J := 0 to Chat.TerminalHistory.Count - 1 do
        HistoryArray.Add(Chat.TerminalHistory[J]);
      ChatObj.Add('terminal_history', HistoryArray);

      ShellArray := TJSONArray.Create;
      for J := 0 to Chat.ShellLog.Count - 1 do
        ShellArray.Add(Chat.ShellLog[J]);
      ChatObj.Add('shell_log', ShellArray);

      // Save terminal output operation boundaries
      OutputMarksArray := TJSONArray.Create;
      for J := 0 to Length(Chat.OutputMarks) - 1 do
      begin
        Mark := Chat.OutputMarks[J];
        MarkObj := TJSONObject.Create;
        MarkObj.Add('output_start', int64(Mark.OutputStart));
        MarkObj.Add('input_kind', Mark.InputKind);
        MarkObj.Add('shell_log_count', Mark.ShellLogCount);
        OutputMarksArray.Add(MarkObj);
      end;
      ChatObj.Add('output_marks', OutputMarksArray);

      ChatsArray.Add(ChatObj);
    end;

    Data := TStringList.Create;
    try
      Data.Text := Root.FormatJSON([], 2);
      Data.SaveToFile(AFileName);
      Result := True;
    finally
      Data.Free;
    end;
  except
    Result := False;
  end;
  Root.Free;
end;

function TCustomOllamaAgent.LoadChatsFromFile(const AFileName: string): boolean;
var
  Data: TJSONData;
  Root, ChatObj: TJSONObject;
  ChatsArray, HistoryArray, ShellArray, OutputMarksArray: TJSONArray;
  Item: TJSONData;
  NewChats: TList;
  Chat: TAgentChat;
  FileData: TStringList;
  I, J, ChatID, MaxID, ChatIndex: integer;
  LaunchDirectory, ChatDirectory, ChatName: string;
  MarkObj: TJSONObject;
  Mark: TTerminalOutputMark;
begin
  Result := False;
  if not FDone or (Trim(AFileName) = string.Empty) then
    Exit;

  Data := nil;
  NewChats := TList.Create;
  FileData := TStringList.Create;
  try
    try
      FileData.LoadFromFile(AFileName);
      Data := GetJSON(FileData.Text);
      if not (Data is TJSONObject) then
        Exit;

      Root := TJSONObject(Data);
      Item := Root.Find('chats');
      if not (Item is TJSONArray) then
        Exit;
      ChatsArray := TJSONArray(Item);

      MaxID := 0;

      for I := 0 to ChatsArray.Count - 1 do
      begin
        if not (ChatsArray.Items[I] is TJSONObject) then
          Continue;

        ChatObj := TJSONObject(ChatsArray.Items[I]);
        ChatID := ChatObj.Get('id', I + 1);
        if ChatID <= 0 then
          ChatID := I + 1;

        Chat := TAgentChat.Create(ChatID, ChatObj.Get('name', 'Chat ' + IntToStr(ChatID)));
        Chat.Archive := ChatObj.Get('archive', 0) <> 0;
        Chat.WorkingDirectory := ChatObj.Get('working_directory', string.Empty);
        Chat.PromptState := ChatObj.Get('prompt_state', string.Empty);
        Item := ChatObj.Find('history');
        Chat.History := HistoryFromJSON(Item);
        Chat.ChatPrompt := ChatObj.Get('chat_prompt', string.Empty);
        TryStrToAgentMode(ChatObj.Get('mode', 'task'), Chat.FMode);

        Item := ChatObj.Find('plan');
        if (Item <> nil) and (Item.JSONType = jtObject) then
          Chat.Plan.LoadFromJSON(Item.AsJSON);

        Chat.TerminalOutput := ChatObj.Get('terminal_output', string.Empty);
        Chat.ContextUsed := ChatObj.Get('context_used', 0);
        Chat.ContextTotal := ChatObj.Get('context_total', 0);

        Item := ChatObj.Find('terminal_history');
        if Item is TJSONArray then
        begin
          HistoryArray := TJSONArray(Item);
          for J := 0 to HistoryArray.Count - 1 do
            Chat.TerminalHistory.Add(HistoryArray.Items[J].AsString);
        end;

        Item := ChatObj.Find('shell_log');
        if Item is TJSONArray then
        begin
          ShellArray := TJSONArray(Item);
          for J := 0 to ShellArray.Count - 1 do
            Chat.ShellLog.Add(ShellArray.Items[J].AsString);
        end;

        // Restore terminal output operation boundaries
        Item := ChatObj.Find('output_marks');
        if Item is TJSONArray then
        begin
          OutputMarksArray := TJSONArray(Item);
          for J := 0 to OutputMarksArray.Count - 1 do
          begin
            if not (OutputMarksArray.Items[J] is TJSONObject) then
              Continue;

            MarkObj := TJSONObject(OutputMarksArray.Items[J]);
            Mark.OutputStart := -1;
            Mark.InputKind := -1;
            Mark.ShellLogCount := 0;
            Mark.ScreenRow := -1;
            Mark.ScreenCol := -1;

            Item := MarkObj.Find('output_start');
            if Item = nil then
              Continue;
            Mark.OutputStart := SizeInt(Item.AsInt64);

            Item := MarkObj.Find('input_kind');
            if Item = nil then
              Continue;
            Mark.InputKind := Item.AsInteger;

            Item := MarkObj.Find('shell_log_count');
            if Item <> nil then
              Mark.ShellLogCount := Item.AsInteger;

            if (Mark.OutputStart < 0) or (Mark.OutputStart > Length(Chat.TerminalOutput)) or
              (Mark.InputKind < 0) or (Mark.InputKind > 3) or (Mark.ShellLogCount < 0) then
              Continue;

            Chat.AddOutputMark(Mark);
          end;
        end;

        NewChats.Add(Chat);
        if ChatID > MaxID then
          MaxID := ChatID;
      end;

      // Preserve the launch directory before restoring any chat
      LaunchDirectory := FRootPath;
      if LaunchDirectory = string.Empty then
        LaunchDirectory := GetCurrentDir;
      LaunchDirectory := ExcludeTrailingPathDelimiter(ExpandFileName(LaunchDirectory));

      // Replace current chats only after the file has been parsed successfully
      for I := 0 to FChats.Count - 1 do
        TAgentChat(FChats[I]).Free;
      FChats.Clear;

      for I := 0 to NewChats.Count - 1 do
        FChats.Add(NewChats[I]);
      NewChats.Clear;

      // Find the last chat matching the launch directory
      ChatIndex := -1;
      for I := FChats.Count - 1 downto 0 do
      begin
        Chat := TAgentChat(FChats[I]);
        if Chat.WorkingDirectory = string.Empty then
          Continue;

        ChatDirectory := ExcludeTrailingPathDelimiter(ExpandFileName(Chat.WorkingDirectory));

        {$IFDEF WINDOWS}
        if SameText(ChatDirectory, LaunchDirectory) then
        {$ELSE}
        if ChatDirectory = LaunchDirectory then
        {$ENDIF}
        begin
          ChatIndex := I;
          Break;
        end;
      end;

      // Reuse the last chat if it is completely empty, otherwise create a new one
      if ChatIndex < 0 then
      begin
        if FChats.Count > 0 then
        begin
          ChatIndex := FChats.Count - 1;
          Chat := TAgentChat(FChats[ChatIndex]);
          if (Trim(Chat.History) = string.Empty) and (Chat.TerminalOutput = string.Empty) and
            (Chat.TerminalHistory.Count = 0) and (Chat.ShellLog.Count = 0) then
          begin
            ChatName := ExtractFileName(ExcludeTrailingPathDelimiter(LaunchDirectory));
            if ChatName = string.Empty then
              ChatName := LaunchDirectory;
            Chat.Name := ChatName;
            // Reassign the directory so the chat is found on the next launch
            Chat.WorkingDirectory := LaunchDirectory;
          end
          else
            ChatIndex := -1;
        end
        else
          ChatIndex := -1;

        if ChatIndex < 0 then
        begin
          Inc(MaxID);
          Chat := TAgentChat.Create(MaxID, 'Chat ' + IntToStr(MaxID));
          Chat.WorkingDirectory := LaunchDirectory;
          FChats.Add(Chat);
          ChatIndex := FChats.Count - 1;
        end;
      end;

      FActiveChat := TAgentChat(FChats[ChatIndex]);
      FNextChatID := MaxID;
      FHistory := FActiveChat.History;
      FContextUsed := FActiveChat.ContextUsed;
      FContextTotal := FActiveChat.ContextTotal;

      // Synchronize the agent workspace with the selected chat
      RootPath := FActiveChat.WorkingDirectory;

      Result := True;
    except
      Result := False;
    end;
  finally
    for I := 0 to NewChats.Count - 1 do
      TAgentChat(NewChats[I]).Free;
    NewChats.Free;
    FileData.Free;
    Data.Free;
  end;
end;

function TCustomOllamaAgent.LoadChatsFromFiles(AFileNames: TStrings; const AStartupDirectory: string;
  ACreateStartupChat: boolean): boolean;
var
  I, ChatIndex, Delta, PreviousChatCount: integer;
  ChatDirectory, LaunchDirectory, ChatName: string;
begin
  Result := False;
  if not FDone or (AFileNames = nil) then
    Exit;

  // Normalize the startup directory
  LaunchDirectory := Trim(AStartupDirectory);
  if LaunchDirectory = string.Empty then
    LaunchDirectory := GetCurrentDir;
  LaunchDirectory := IncludeTrailingPathDelimiter(ExpandFileName(LaunchDirectory));

  ClearChats;

  // Load chats in the supplied order
  for I := 0 to AFileNames.Count - 1 do
    LoadChatFromFile(AFileNames[I]);

  // Keep only saved chats when restoring the active chat
  if not ACreateStartupChat then
    Exit(ChatCount > 0);

  // Find the last chat matching the startup directory
  ChatIndex := -1;
  for I := ChatCount - 1 downto 0 do
  begin
    ChatDirectory := Chats[I].WorkingDirectory;
    if ChatDirectory = string.Empty then
      Continue;
    ChatDirectory := IncludeTrailingPathDelimiter(ExpandFileName(ChatDirectory));

    {$IFDEF WINDOWS}
    if SameText(ChatDirectory, LaunchDirectory) then
    {$ELSE}
    if ChatDirectory = LaunchDirectory then
    {$ENDIF}
    begin
      ChatIndex := I;
      Break;
    end;
  end;

  if ChatIndex >= 0 then
  begin
    // Activate the matching chat without changing the list order
    Delta := ChatIndex - (ChatCount - 1);
    if Delta <> 0 then
      SwitchChat(Delta);
  end
  else
  begin
    // Replace the last chat only when it has a default name
    ChatIndex := -1;
    if ChatCount > 0 then
    begin
      ChatIndex := ChatCount - 1;

      if Chats[ChatIndex].IsEmpty then
      begin
        ChatName := ExtractFileName(ExcludeTrailingPathDelimiter(LaunchDirectory));
        if ChatName = string.Empty then
          ChatName := LaunchDirectory;

        PreviousChatCount := ChatCount;

        // Delete the empty chat and create a replacement
        if DeleteActiveChat then
        begin
          if PreviousChatCount > 1 then
            NewChat(ChatName);

          if Assigned(FActiveChat) then
          begin
            FActiveChat.Name := ChatName;
            FActiveChat.WorkingDirectory := LaunchDirectory;
            FActiveChat.MarkSessionActive;
            RootPath := LaunchDirectory;
          end;

          ChatIndex := ChatCount - 1;
        end;
      end
      else
        ChatIndex := -1;
    end;

    if ChatIndex < 0 then
    begin
      // Create a new chat named after the startup directory
      ChatName := ExtractFileName(ExcludeTrailingPathDelimiter(LaunchDirectory));
      if ChatName = string.Empty then
        ChatName := LaunchDirectory;
      NewChat(ChatName);
      RootPath := LaunchDirectory;
    end;
  end;

  Result := True;
end;

function TCustomOllamaAgent.SaveChatToFile(AChat: TAgentChat; const AFileName: string): boolean;
var
  Root, ChatObj: TJSONObject;
  HistoryArray, ShellArray: TJSONArray;
  Data: TStringList;
  I: integer;
  OutputMarksArray: TJSONArray;
  MarkObj: TJSONObject;
  Mark: TTerminalOutputMark;
begin
  Result := False;
  if not Assigned(AChat) or (Trim(AFileName) = string.Empty) then
    Exit;
  if not AChat.SessionActive then
  begin
    Result := True;
    Exit;
  end;

  Root := TJSONObject.Create;
  try
    ChatObj := TJSONObject.Create;
    ChatObj.Add('id', AChat.ID);
    ChatObj.Add('name', AChat.Name);
    ChatObj.Add('archive', Ord(AChat.Archive));
    ChatObj.Add('working_directory', AChat.WorkingDirectory);
    ChatObj.Add('prompt_state', AChat.PromptState);
    ChatObj.Add('history', HistoryToJSONData(AChat.History));
    ChatObj.Add('chat_prompt', AChat.ChatPrompt);
    ChatObj.Add('prompt_draft', AChat.PromptDraft);
    ChatObj.Add('mode', AgentModeToString(AChat.Mode));
    if not AChat.Plan.IsEmpty then
      ChatObj.Add('plan', GetJSON(AChat.Plan.ToJSON));
    ChatObj.Add('context_used', AChat.ContextUsed);
    ChatObj.Add('context_total', AChat.ContextTotal);
    ChatObj.Add('terminal_output', AChat.TerminalOutput);

    HistoryArray := TJSONArray.Create;
    for I := 0 to AChat.TerminalHistory.Count - 1 do
      HistoryArray.Add(AChat.TerminalHistory[I]);
    ChatObj.Add('terminal_history', HistoryArray);

    ShellArray := TJSONArray.Create;
    for I := 0 to AChat.ShellLog.Count - 1 do
      ShellArray.Add(AChat.ShellLog[I]);
    ChatObj.Add('shell_log', ShellArray);

    // Save terminal output operation boundaries
    OutputMarksArray := TJSONArray.Create;
    for I := 0 to Length(AChat.OutputMarks) - 1 do
    begin
      Mark := AChat.OutputMarks[I];
      MarkObj := TJSONObject.Create;
      MarkObj.Add('output_start', int64(Mark.OutputStart));
      MarkObj.Add('input_kind', Mark.InputKind);
      MarkObj.Add('shell_log_count', Mark.ShellLogCount);
      OutputMarksArray.Add(MarkObj);
    end;
    ChatObj.Add('output_marks', OutputMarksArray);

    Root.Add('version', 1);
    Root.Add('chat', ChatObj);

    Data := TStringList.Create;
    try
      Data.Text := Root.FormatJSON([], 2);
      Data.SaveToFile(AFileName);
      Result := True;
      AChat.ResetSessionActive;
    finally
      Data.Free;
    end;
  except
    Result := False;
  end;
  Root.Free;
end;

function TCustomOllamaAgent.SaveChatToFile(const AFileName: string): boolean;
begin
  Result := SaveChatToFile(FActiveChat, AFileName);
end;

function TCustomOllamaAgent.LoadChatFromFile(const AFileName: string): TAgentChat;
var
  Data: TJSONData;
  Root, ChatObj: TJSONObject;
  Item: TJSONData;
  HistoryArray, ShellArray: TJSONArray;
  FileData: TStringList;
  I, ChatID: integer;
  OutputMarksArray: TJSONArray;
  MarkObj: TJSONObject;
  Mark: TTerminalOutputMark;
begin
  Result := nil;
  if not FDone or (Trim(AFileName) = string.Empty) then
    Exit;

  Data := nil;
  FileData := TStringList.Create;
  try
    try
      FileData.LoadFromFile(AFileName);
      Data := GetJSON(FileData.Text);
      if not (Data is TJSONObject) then
        Exit;

      Root := TJSONObject(Data);
      Item := Root.Find('chat');
      if Item is TJSONObject then
        ChatObj := TJSONObject(Item)
      else
        ChatObj := Root;

      ChatID := ChatObj.Get('id', 0);
      if (ChatID <= 0) or (GetChatIndexByID(ChatID) >= 0) then
      begin
        Inc(FNextChatID);
        ChatID := FNextChatID;
      end
      else if ChatID > FNextChatID then
        FNextChatID := ChatID;

      Result := TAgentChat.Create(ChatID, ChatObj.Get('name', 'Chat ' + IntToStr(ChatID)));
      Result.Archive := ChatObj.Get('archive', 0) <> 0;
      Result.WorkingDirectory := ChatObj.Get('working_directory', FRootPath);
      Result.PromptState := ChatObj.Get('prompt_state', string.Empty);
      Item := ChatObj.Find('history');
      Result.History := HistoryFromJSON(Item);
      Result.ChatPrompt := ChatObj.Get('chat_prompt', string.Empty);
      Result.PromptDraft := ChatObj.Get('prompt_draft', string.Empty);
      TryStrToAgentMode(ChatObj.Get('mode', 'task'), Result.FMode);

      Item := ChatObj.Find('plan');
      if (Item <> nil) and (Item.JSONType = jtObject) then
        Result.Plan.LoadFromJSON(Item.AsJSON);

      Result.TerminalOutput := ChatObj.Get('terminal_output', string.Empty);
      Result.ContextUsed := ChatObj.Get('context_used', 0);
      Result.ContextTotal := ChatObj.Get('context_total', 0);

      Item := ChatObj.Find('terminal_history');
      if Item is TJSONArray then
      begin
        HistoryArray := TJSONArray(Item);
        for I := 0 to HistoryArray.Count - 1 do
          Result.TerminalHistory.Add(HistoryArray.Items[I].AsString);
      end;

      Item := ChatObj.Find('shell_log');
      if Item is TJSONArray then
      begin
        ShellArray := TJSONArray(Item);
        for I := 0 to ShellArray.Count - 1 do
          Result.ShellLog.Add(ShellArray.Items[I].AsString);
      end;

      // Restore terminal output operation boundaries
      Item := ChatObj.Find('output_marks');
      if Item is TJSONArray then
      begin
        OutputMarksArray := TJSONArray(Item);
        for I := 0 to OutputMarksArray.Count - 1 do
        begin
          if not (OutputMarksArray.Items[I] is TJSONObject) then
            Continue;

          MarkObj := TJSONObject(OutputMarksArray.Items[I]);
          Mark.OutputStart := -1;
          Mark.InputKind := -1;
          Mark.ShellLogCount := 0;
          Mark.ScreenRow := -1;
          Mark.ScreenCol := -1;

          Item := MarkObj.Find('output_start');
          if Item = nil then
            Continue;
          Mark.OutputStart := SizeInt(Item.AsInt64);

          Item := MarkObj.Find('input_kind');
          if Item = nil then
            Continue;
          Mark.InputKind := Item.AsInteger;

          Item := MarkObj.Find('shell_log_count');
          if Item <> nil then
            Mark.ShellLogCount := Item.AsInteger;

          if (Mark.OutputStart < 0) or (Mark.OutputStart > Length(Result.TerminalOutput)) or
            (Mark.InputKind < 0) or (Mark.InputKind > 3) or (Mark.ShellLogCount < 0) then
            Continue;

          Result.AddOutputMark(Mark);
        end;
      end;

      // Loaded data must not count as session changes
      Result.ResetSessionActive;
      FChats.Add(Result);
      FActiveChat := Result;
      FHistory := Result.History;
      FContextUsed := Result.ContextUsed;
      FContextTotal := Result.ContextTotal;
      if Result.WorkingDirectory <> string.Empty then
        RootPath := Result.WorkingDirectory
      else
        Result.WorkingDirectory := FRootPath;
    except
      FreeAndNil(Result);
    end;
  finally
    FileData.Free;
    Data.Free;
  end;
end;

function TCustomOllamaAgent.SaveProjectData: boolean;
var
  ProjectObj, ChatItem: TJSONObject;
  ChatsArray: TJSONArray;
  Chat: TAgentChat;
  I: integer;
  ProjectDir, ChatsDir, ChatFileName: string;
  Data: TStringList;
  SearchRec: TSearchRec;
  FindResult: integer;
  SavedFiles: TStringList;
begin
  Result := False;

  // Temporary sessions must never save project data
  if FDisableChatAutoSave then
    Exit;

  if Trim(FAppName) = string.Empty then
    Exit;

  ProjectDir := GetProjectDirectory(FAppName, FProjectName);
  ChatsDir := GetProjectChatsDirectory(FAppName, FProjectName);

  if not ForceDirectories(ProjectDir) then
    Exit;

  ProjectObj := TJSONObject.Create;
  ChatsArray := TJSONArray.Create;
  SavedFiles := TStringList.Create;
  try
    try
      ProjectObj.Add('Name', FProjectName);
      ProjectObj.Add('ProjectPrompt', FProjectPrompt);

      if Assigned(FActiveChat) then
      begin
        FActiveChat.ContextUsed := FContextUsed;
        FActiveChat.ContextTotal := FContextTotal;
        ProjectObj.Add('ActiveChatID', FActiveChat.ID);
      end
      else
        ProjectObj.Add('ActiveChatID', 0);

      for I := 0 to FChats.Count - 1 do
      begin
        Chat := TAgentChat(FChats[I]);
        ChatFileName := GetProjectChatFileName(Chat);

        if not SaveChatToFile(Chat, IncludeTrailingPathDelimiter(ChatsDir) + ChatFileName) then
          Exit;

        SavedFiles.Add(ChatFileName);

        ChatItem := TJSONObject.Create;
        ChatItem.Add('ID', Chat.ID);
        ChatItem.Add('Name', Chat.Name);
        ChatItem.Add('WorkingDirectory', Chat.WorkingDirectory);
        ChatItem.Add('File', ChatFileName);
        ChatsArray.Add(ChatItem);
      end;

      ProjectObj.Add('Chats', ChatsArray);
      ChatsArray := nil;

      Data := TStringList.Create;
      try
        Data.Text := ProjectObj.FormatJSON;
        Data.SaveToFile(IncludeTrailingPathDelimiter(ProjectDir) + 'project.json');
      finally
        Data.Free;
      end;

      // Remove chat files that no longer belong to the project
      FindResult := FindFirst(IncludeTrailingPathDelimiter(ChatsDir) + '*.json', faAnyFile, SearchRec);
      if FindResult = 0 then
      try
        repeat
          if ((SearchRec.Attr and faDirectory) = 0) and (SavedFiles.IndexOf(SearchRec.Name) < 0) then
            DeleteFile(IncludeTrailingPathDelimiter(ChatsDir) + SearchRec.Name);
          FindResult := FindNext(SearchRec);
        until FindResult <> 0;
      finally
        FindClose(SearchRec);
      end;

      Result := True;
    except
      Result := False;
    end;
  finally
    SavedFiles.Free;
    ChatsArray.Free;
    ProjectObj.Free;
  end;
end;

function TCustomOllamaAgent.LoadProjectData(const AProjectName: string; ARestoreActiveChat: boolean): boolean;
var
  Data: TJSONData;
  ProjectObj, ChatItem: TJSONObject;
  ChatsArray: TJSONArray;
  ChatFiles: TStringList;
  FileData: TStringList;
  ProjectDir, ChatsDir, ChatFileName, TerminalPath: string;
  ActiveChatID, I, TargetIndex: integer;
  V: TJSONData;
begin
  Result := False;

  if Trim(FAppName) = string.Empty then
    Exit;

  ProjectDir := GetProjectDirectory(FAppName, AProjectName);
  ChatsDir := GetProjectChatsDirectory(FAppName, AProjectName);
  TerminalPath := FRootPath;

  if TerminalPath = string.Empty then
    TerminalPath := GetCurrentDir;

  FileData := TStringList.Create;
  ChatFiles := TStringList.Create;
  try
    try
      if not FileExists(IncludeTrailingPathDelimiter(ProjectDir) + 'project.json') then
        Exit;

      FileData.LoadFromFile(IncludeTrailingPathDelimiter(ProjectDir) + 'project.json');
      Data := GetJSON(FileData.Text);
      try
        if Data.JSONType <> jtObject then
          Exit;

        ProjectObj := TJSONObject(Data);
        FProjectName := AProjectName;
        FProjectPrompt := ProjectObj.Get('ProjectPrompt', string.Empty);
        ActiveChatID := ProjectObj.Get('ActiveChatID', 0);

        // Restore project metadata only during one-shot execution
        if FDisableChatAutoSave then
        begin
          RootPath := TerminalPath;
          Exit(True);
        end;

        V := ProjectObj.Find('Chats');
        if (V = nil) or (V.JSONType <> jtArray) then
          Exit;

        ChatsArray := TJSONArray(V);

        for I := 0 to ChatsArray.Count - 1 do
        begin
          if not (ChatsArray.Items[I] is TJSONObject) then
            Continue;

          ChatItem := TJSONObject(ChatsArray.Items[I]);
          ChatFileName := ChatItem.Get('File', string.Empty);

          if (ChatFileName = string.Empty) or (ExtractFileName(ChatFileName) <> ChatFileName) then
            Continue;

          ChatFileName := IncludeTrailingPathDelimiter(ChatsDir) + ChatFileName;
          if FileExists(ChatFileName) then
            ChatFiles.Add(ChatFileName);
        end;

        if not LoadChatsFromFiles(ChatFiles, TerminalPath, not ARestoreActiveChat) then
          Exit;

        // Restore the active chat by its stable ID
        if ARestoreActiveChat then
        begin
          TargetIndex := -1;

          for I := 0 to ChatCount - 1 do
            if Chats[I].ID = ActiveChatID then
            begin
              TargetIndex := I;
              Break;
            end;

          if TargetIndex >= 0 then
          begin
            // Preserve the current chat context before switching
            if Assigned(FActiveChat) then
            begin
              FActiveChat.ContextUsed := FContextUsed;
              FActiveChat.ContextTotal := FContextTotal;
            end;

            FActiveChat := TAgentChat(FChats[TargetIndex]);
            FHistory := FActiveChat.History;
            FContextUsed := FActiveChat.ContextUsed;
            FContextTotal := FActiveChat.ContextTotal;
          end;
        end;

        // Restore the working directory from the active chat
        if Assigned(FActiveChat) and (FActiveChat.WorkingDirectory <> string.Empty) then
          RootPath := FActiveChat.WorkingDirectory
        else
          RootPath := TerminalPath;

        Result := True;
      finally
        Data.Free;
      end;
    except
      Result := False;
    end;
  finally
    ChatFiles.Free;
    FileData.Free;
  end;
end;

procedure TCustomOllamaAgent.HandleProjectCommand(const AAction, AValue: string; var AResult: string; var AAllow: boolean);
var
  AProjectName, ProjectDir, CurrentName, OldProjectDir: string;
  TargetProjectDir, FallbackProject: string;
  SearchRec: TSearchRec;
  FindResult, I: integer;
  Projects: TStringList;
  CreateDefaultProject: boolean;
begin
  AResult := string.Empty;
  AAllow := True;

  if Trim(FAppName) = string.Empty then
  begin
    AAllow := False;
    AResult := rsError + rsProjectAppNameNotConfigured;
    Exit;
  end;

  CurrentName := FProjectName;

  if AAction = 'get' then
  begin
    AResult := rsProjectsHeader;
    FindResult := FindFirst(IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + '*', faDirectory, SearchRec);

    if FindResult = 0 then
    try
      repeat
        if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
          Continue;

        ProjectDir := IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + SearchRec.Name + PathDelim + 'project.json';

        if not FileExists(ProjectDir) then
          Continue;

        if SameText(SearchRec.Name, CurrentName) then
          AResult := AResult + LineEnding + '* ' + SearchRec.Name
        else
          AResult := AResult + LineEnding + '  ' + SearchRec.Name;
      until FindNext(SearchRec) <> 0;
    finally
      FindClose(SearchRec);
    end;
    Exit;
  end;

  if AAction = 'getprompt' then
  begin
    AResult := 'projectprompt = ' + FProjectPrompt;
    Exit;
  end;

  if AAction = 'setprompt' then
  begin
    FProjectPrompt := AValue;

    if not SaveProjectData then
    begin
      AAllow := False;
      AResult := rsError + rsProjectSaveFailed;
      Exit;
    end;

    DoSettingsChanged;
    AResult := rsProjectPromptUpdated;
    Exit;
  end;

  if AAction = 'setname' then
  begin
    AProjectName := Trim(AValue);

    if AProjectName = string.Empty then
    begin
      AAllow := False;
      AResult := rsError + rsProjectNameEmpty;
      Exit;
    end;

    if AProjectName = CurrentName then
    begin
      AResult := 'project = ' + CurrentName;
      Exit;
    end;

    OldProjectDir := GetProjectDirectory(FAppName, CurrentName);
    ProjectDir := GetProjectDirectory(FAppName, AProjectName);

    if DirectoryExists(ProjectDir) and (not SameText(ExpandFileName(OldProjectDir), ExpandFileName(ProjectDir))) then
    begin
      AAllow := False;
      AResult := rsError + Format(rsProjectAlreadyExists, [AProjectName]);
      Exit;
    end;

    if not SaveProjectData then
    begin
      AAllow := False;
      AResult := rsError + rsProjectSaveCurrentFailed;
      Exit;
    end;

    if not SameText(ExpandFileName(OldProjectDir), ExpandFileName(ProjectDir)) then
      if not RenameFile(OldProjectDir, ProjectDir) then
      begin
        AAllow := False;
        AResult := rsError + rsProjectRenameFailed;
        Exit;
      end;

    FProjectName := AProjectName;

    if not SaveProjectData then
    begin
      FProjectName := CurrentName;
      RenameFile(ProjectDir, OldProjectDir);
      AAllow := False;
      AResult := rsError + rsProjectSaveRenamedFailed;
      Exit;
    end;

    DoSettingsChanged;
    AResult := 'project = ' + AProjectName;
    Exit;
  end;

  AProjectName := Trim(AValue);

  if AProjectName = string.Empty then
  begin
    AAllow := False;
    AResult := rsProjectNameEmpty;
    Exit;
  end;

  ProjectDir := GetProjectDirectory(FAppName, AProjectName);

  if AAction = 'new' then
  begin
    if DirectoryExists(ProjectDir) then
    begin
      AAllow := False;
      AResult := rsError + Format(rsProjectAlreadyExists, [AProjectName]);
      Exit;
    end;

    if not SaveProjectData then
    begin
      AAllow := False;
      AResult := rsError + rsProjectSaveCurrentFailed;
      Exit;
    end;

    if not ForceDirectories(GetProjectChatsDirectory(FAppName, AProjectName)) then
    begin
      AAllow := False;
      AResult := rsError + rsProjectDirectoryCreateFailed;
      Exit;
    end;

    FProjectName := AProjectName;
    FProjectPrompt := string.Empty;
    ClearChats;
    NewChat;

    if not SaveProjectData then
    begin
      AAllow := False;
      AResult := rsError + rsProjectSaveNewFailed;
      Exit;
    end;

    DoSettingsChanged;
    AResult := 'project = ' + AProjectName;
    Exit;
  end;

  if AAction = 'set' then
  begin
    if not FileExists(IncludeTrailingPathDelimiter(ProjectDir) + 'project.json') then
    begin
      AAllow := False;
      AResult := rsError + Format(rsProjectNotFound, [AProjectName]);
      Exit;
    end;

    if SameText(AProjectName, CurrentName) then
    begin
      AResult := 'project = ' + CurrentName;
      Exit;
    end;

    if not SaveProjectData then
    begin
      AAllow := False;
      AResult := rsError + rsProjectSaveCurrentFailed;
      Exit;
    end;

    if not LoadProjectData(AProjectName) then
    begin
      AAllow := False;
      AResult := rsError + Format(rsProjectLoadFailed, [AProjectName]);
      Exit;
    end;

    DoSettingsChanged;
    AResult := 'project = ' + FProjectName;
    Exit;
  end;

  if AAction = 'removeproject' then
  begin
    if (Length(AProjectName) >= 2) and (AProjectName[1] = '"') and (AProjectName[Length(AProjectName)] = '"') then
      AProjectName := Copy(AProjectName, 2, Length(AProjectName) - 2);

    if AProjectName = string.Empty then
    begin
      AAllow := False;
      AResult := rsProjectRemoveUsage;
      Exit;
    end;

    TargetProjectDir := GetProjectDirectory(FAppName, AProjectName);

    if not FileExists(IncludeTrailingPathDelimiter(TargetProjectDir) + 'project.json') then
    begin
      AAllow := False;
      AResult := rsError + Format(rsProjectNotFound, [AProjectName]);
      Exit;
    end;

    CreateDefaultProject := False;

    if SameText(AProjectName, CurrentName) then
    begin
      Projects := TStringList.Create;
      try
        FindResult := FindFirst(IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + '*', faDirectory, SearchRec);

        if FindResult = 0 then
        try
          repeat
            if (SearchRec.Name = '.') or (SearchRec.Name = '..') or SameText(SearchRec.Name, AProjectName) then
              Continue;

            ProjectDir := IncludeTrailingPathDelimiter(GetProjectsDirectory(FAppName)) + SearchRec.Name +
              PathDelim + 'project.json';

            if FileExists(ProjectDir) then
              Projects.Add(SearchRec.Name);
          until FindNext(SearchRec) <> 0;
        finally
          FindClose(SearchRec);
        end;

        FallbackProject := string.Empty;

        for I := 0 to Projects.Count - 1 do
          if SameText(Projects[I], 'default') then
          begin
            FallbackProject := Projects[I];
            Break;
          end;

        if (FallbackProject = string.Empty) and (Projects.Count > 0) then
          FallbackProject := Projects[0];

        CreateDefaultProject := FallbackProject = string.Empty;
      finally
        Projects.Free;
      end;

      if not SaveProjectData then
      begin
        AAllow := False;
        AResult := rsError + rsProjectSaveCurrentFailed;
        Exit;
      end;

      if not CreateDefaultProject then
        if not LoadProjectData(FallbackProject) then
        begin
          AAllow := False;
          AResult := rsError + Format(rsProjectLoadFallbackFailed, [FallbackProject]);
          Exit;
        end;
    end;

    if not DeleteProjectDirectory(TargetProjectDir) then
    begin
      if SameText(AProjectName, CurrentName) and not CreateDefaultProject then
        LoadProjectData(CurrentName);

      AAllow := False;
      AResult := rsError + rsProjectDeleteFailed;
      Exit;
    end;

    // Create a fresh default project when the last project was deleted
    if CreateDefaultProject then
    begin
      FProjectName := 'default';
      FProjectPrompt := string.Empty;
      ClearChats;
      NewChat;

      if not SaveProjectData then
      begin
        AAllow := False;
        AResult := rsError + rsProjectCreateDefaultFailed;
        Exit;
      end;
    end;

    DoSettingsChanged;

    if SameText(AProjectName, CurrentName) then
      AResult := Format(rsProjectDeletedCurrent, [AProjectName, LineEnding, FProjectName])
    else
      AResult := Format(rsProjectDeleted, [AProjectName]);

    Exit;
  end;

  AAllow := False;
  AResult := rsError + rsProjectUnknownCommand;
end;

procedure TCustomOllamaAgent.RunAsync(const AText: string);
begin
  if not FDone then
    Exit;
  if not FKeepHistory then
  begin
    FContextUsed := 0;
    FContextTotal := 0;
  end;
  if Assigned(FActiveChat) then
  begin
    FHistory := FActiveChat.History;
    if FKeepHistory then
    begin
      FContextUsed := FActiveChat.ContextUsed;
      FContextTotal := FActiveChat.ContextTotal;
    end;
    FActiveChat.MarkSessionActive;
  end;

  // Store context usage before the current run
  FRunContextStart := FContextUsed;
  FRunContextCheckpoint := FContextUsed;

  FDone := False;
  FCancelled := False;
  FFinalAnswer := '';
  FRunStats := Default(TAgentRunStats);
  FRunStartTick := GetTickCount64;
  // Only apply explicit override here, model query happens in worker thread
  if Assigned(FOllamaManager) and (FOllamaManager.NumCtx > 0) then
    FContextTotal := FOllamaManager.NumCtx;
  TOllamaAgentThread.Create(Self, AText);
end;

function TCustomOllamaAgent.Run(const AText: string): string;
begin
  RunAsync(AText);
  while not FDone do
    CheckSynchronize(50);
  CheckSynchronize(0);
  Result := FFinalAnswer;
end;

procedure TCustomOllamaAgent.Cancel;
begin
  FCancelled := True;
end;

procedure TCustomOllamaAgent.ClearHistory;
begin
  FHistory := string.Empty;
  if Assigned(FActiveChat) then
  begin
    FActiveChat.History := string.Empty;
    FActiveChat.PromptState := string.Empty;
    FActiveChat.Plan.Clear;
  end;
end;

function TCustomOllamaAgent.RemoveLastExchange: boolean;
var
  Data: TJSONData;
  Messages: TJSONArray;
  I, UserIndex: integer;
begin
  Result := False;

  // Do not modify history while the agent is processing a request
  if not FDone then
    Exit;

  // Use the active chat as the source of truth
  if Assigned(FActiveChat) then
    FHistory := FActiveChat.History;

  if FHistory = string.Empty then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(FHistory);
      if (Data = nil) or (Data.JSONType <> jtArray) then
        Exit;

      Messages := TJSONArray(Data);
      UserIndex := -1;

      // Find the last user message
      for I := Messages.Count - 1 downto 0 do
      begin
        if Messages.Items[I].JSONType <> jtObject then
          Continue;
        if TJSONObject(Messages.Items[I]).Get('role', '') = 'user' then
        begin
          UserIndex := I;
          Break;
        end;
      end;

      if UserIndex < 0 then
        Exit;

      // Remove the user message and all following assistant and tool messages
      while Messages.Count > UserIndex do
        Messages.Delete(UserIndex);

      FHistory := Messages.AsJSON;
      if Assigned(FActiveChat) then
      begin
        FActiveChat.History := FHistory;
        FActiveChat.ContextUsed := 0;
      end;

      FContextUsed := 0;
      Result := True;
    except
      Result := False;
    end;
  finally
    Data.Free;
  end;
end;

function TCustomOllamaAgent.BuildExecShellInstructions(const AShell: string): string;
var
  ShellDesc: string;
  {$IFDEF WINDOWS}
  ShellName: string;
  {$ENDIF}
begin
  // Resolve the configured shell
  ShellDesc := Trim(AShell);

  if ShellDesc = string.Empty then
  begin
    {$IFDEF WINDOWS}
    ShellDesc := 'cmd.exe';
    {$ELSE}
    ShellDesc := '/bin/sh';
    {$ENDIF}
  end;

  Result := '- Shell for exec_command: ' + ShellDesc + LineEnding +
    '- STRICT RULE: The selected shell determines command syntax. Never mix syntax, ' +
    'operators, quoting rules or utilities from different shells.' + LineEnding +
    '- The shell specified in exec_command.shell overrides the configured default. ' +
    'If omitted or native, use the configured default shell.' + LineEnding +
    '- Before execution, verify command names, options, syntax, quoting and redirections ' + 'for the selected shell.' + LineEnding;

  {$IFDEF WINDOWS}
  ShellName := LowerCase(ExtractFileName(StringReplace(ShellDesc, '/', PathDelim, [rfReplaceAll])));

  case ShellName of
    'cmd.exe', 'cmd', 'command.com':
      Result := Result + '- SHELL: Windows CMD. Use CMD syntax, not PowerShell, Bash or Unix syntax.' +
        LineEnding + '- Use native commands such as dir, cd, copy, xcopy, robocopy, move, del, mkdir, ' +
        'rmdir, type, echo, findstr, where, sort and more.' + LineEnding +
        '- STRICTLY FORBIDDEN: pwd, head, tail, grep, egrep, fgrep, sed, awk, cat, ls, wc, ' +
        'cut, uniq, xargs, tac, tr, tee and Unix find.' + LineEnding +
        '- Use cd without arguments to display the current directory.' + LineEnding +
        '- Never use Unix options or syntax, including /dev/null, /dev/stderr, $(...), ' +
        'backticks, Bash tests or sh/bash scripts.' + LineEnding +
        '- The forbidden command list applies to executable names, not file names, ' + 'paths, arguments or ordinary text.' +
        LineEnding + '- Use findstr instead of grep, type instead of cat, dir instead of ls, ' +
        'more instead of less, and for /f for basic text processing.' + LineEnding +
        '- Use findstr /n for line numbers and more +N to skip the first N lines. ' +
        'Use dir /s /b filename for recursive file searches.' + LineEnding +
        '- Use where to locate executables. Do not add unsupported options such as /b.' + LineEnding +
        '- Use "%VARIABLE%" for environment variables. Use set VARIABLE=value to assign ' +
        'variables and echo %VARIABLE% to display them.' + LineEnding +
        '- Use "|" for pipelines, "&" for sequential commands, "&&" for success-only ' +
        'chaining and "||" for failure-only chaining.' + LineEnding +
        '- Never use ";" as a command separator. Use "&" or "&&" as appropriate.' + LineEnding +
        '- Use "cd /d" when changing directories across drives.' + LineEnding +
        '- Use double quotes for paths and arguments containing spaces. ' + 'CMD does not use single quotes for string quoting.' +
        LineEnding + '- Use ">" to overwrite, ">>" to append, "2>" to redirect errors, ' +
        '"2>&1" to merge output and "nul" to discard output.' + LineEnding +
        '- Use "2>nul" to suppress errors. Never use "/dev/null" or other Unix targets.' + LineEnding +
        '- Use for and for /f for iteration and text processing. Use "%A" for interactive ' +
        'commands and "%%A" in batch files.' + LineEnding +
        '- Use if, if exist, if errorlevel and set /a for conditions and arithmetic. ' +
        'Do not use Bash tests or PowerShell operators.' + LineEnding +
        '- Use "^" to escape CMD special characters when necessary. Be careful with &, |, ' +
        '<, >, ^ and parentheses.' + LineEnding + '- Do not use PowerShell syntax such as "$variable", "$()", "-eq", "-like", ' +
        'backticks or PowerShell command chaining.' + LineEnding +
        '- Use the actual workspace path and Windows drive letters. Never invent Linux ' +
        'paths such as /workspace. Verify directories and executables before use.' + LineEnding +
        '- If an operation requires a Unix-only utility, find a native CMD alternative ' +
        'or use another available tool. Never assume the utility is installed.' + LineEnding +
        '- If unsure about CMD syntax, simplify the command and use native CMD commands.';

    'powershell.exe', 'powershell':
      Result := Result + '- SHELL: Windows PowerShell 5.1. Use PowerShell cmdlets and syntax exclusively.' +
        LineEnding + '- Prefer native cmdlets such as Get-ChildItem, Set-Location, Get-Content, ' +
        'Set-Content, Copy-Item, Move-Item, Remove-Item, Select-String, Where-Object and Sort-Object.' +
        LineEnding + '- STRICTLY FORBIDDEN: Unix utilities and options, including head, tail, grep, ' +
        'egrep, fgrep, sed, awk, wc, cut, uniq, xargs, tac, tr and Unix find.' + LineEnding +
        '- Do not rely on aliases such as cat, ls, sort or tee. Use full cmdlet names.' + LineEnding +
        '- Use Get-Content instead of cat, Select-Object -First/-Last instead of head/tail, ' +
        'Measure-Object -Line instead of wc -l, Sort-Object instead of Unix sort, ' + 'and Get-ChildItem instead of Unix find.' +
        LineEnding + '- Use Get-ChildItem -Force instead of ls -la. Use -Recurse for recursive searches.' +
        LineEnding + '- NEVER translate Unix options directly into PowerShell parameters. Options such as ' +
        '-la, -l, -a, -r, -n and -h are invalid unless supported by the target command.' + LineEnding +
        '- When replacing a Unix command, rewrite the entire command using native PowerShell ' +
        'syntax, including its options and arguments.' + LineEnding +
        '- NEVER use forbidden Unix utilities, even in pipelines. Use Select-Object -First 20 ' +
        'instead of head -20.' + LineEnding +
        '- Use Get-ChildItem with -Recurse and Where-Object for recursive enumeration and filtering.' +
        LineEnding + '- Use Get-Command to locate commands and executables. Use where.exe when the ' +
        'Windows where utility is required.' + LineEnding +
        '- Use "$variable" for variables and "$env:VARIABLE" for environment variables. ' +
        'Use "$variable = value" for assignments.' + LineEnding +
        '- Use ";" to separate commands. Do not use "&&" or "||": these operators are not ' +
        'supported in Windows PowerShell 5.1.' + LineEnding +
        '- Use "2>$null" to discard errors, ">$null" to discard standard output and ' +
        '"2>&1" to merge error output into standard output.' + LineEnding +
        '- Use PowerShell comparison operators such as -eq, -ne, -lt, -gt, -like and -match. ' +
        'Do not use CMD or Bash conditional syntax.' + LineEnding +
        '- Use double quotes for expandable strings and single quotes for literal strings. ' +
        'Use backticks only for PowerShell escaping when necessary.' + LineEnding +
        '- Do not use Bash loops, Unix command substitution or /dev/null.' + LineEnding +
        '- Use Windows paths and PowerShell syntax. Do not assume CMD or Unix syntax.' + LineEnding +
        '- PowerShell pipelines pass objects, not plain text. Use cmdlets to filter, ' +
        'transform and format pipeline data.' + LineEnding +
        '- If an operation requires a Unix-only utility, use a native PowerShell alternative ' +
        'or another available tool.' + LineEnding +
        '- If unsure about compatibility, use syntax supported by Windows PowerShell 5.1.';

    'pwsh.exe', 'pwsh':
      Result := Result + '- SHELL: PowerShell 7. Use PowerShell cmdlets and syntax exclusively.' +
        LineEnding + '- Prefer native cmdlets such as Get-ChildItem, Set-Location, Get-Content, ' +
        'Set-Content, Copy-Item, Move-Item, Remove-Item, Select-String, Where-Object and Sort-Object.' +
        LineEnding + '- STRICTLY FORBIDDEN: Unix utilities and options, including head, tail, grep, ' +
        'egrep, fgrep, sed, awk, wc, cut, uniq, xargs, tac, tr and Unix find.' + LineEnding +
        '- Do not rely on aliases such as cat, ls, sort or tee. Use full cmdlet names.' + LineEnding +
        '- Use Get-Content instead of cat, Select-Object -First/-Last instead of head/tail, ' +
        'Measure-Object -Line instead of wc -l, Sort-Object instead of Unix sort, ' + 'and Get-ChildItem instead of Unix find.' +
        LineEnding + '- Use Get-ChildItem -Force instead of ls -la. Use -Recurse for recursive searches.' +
        LineEnding + '- NEVER translate Unix options directly into PowerShell parameters. Options such as ' +
        '-la, -l, -a, -r, -n and -h are invalid unless supported by the target command.' + LineEnding +
        '- When replacing a Unix command, rewrite the entire command using native PowerShell ' +
        'syntax, including its options and arguments.' + LineEnding +
        '- NEVER use forbidden Unix utilities, even in pipelines. Use Select-Object -First 20 ' +
        'instead of head -20.' + LineEnding +
        '- Use Get-ChildItem with -Recurse and Where-Object for recursive enumeration and filtering.' +
        LineEnding + '- Use Get-Command to locate commands and executables. Use where.exe when the ' +
        'Windows where utility is required.' + LineEnding +
        '- Use "$variable" for variables and "$env:VARIABLE" for environment variables. ' +
        'Use "$variable = value" for assignments.' + LineEnding +
        '- Use ";" to separate commands. Use "&&" for success-only chaining and "||" ' + 'for failure-only chaining.' +
        LineEnding + '- Use "2>$null" to discard errors, ">$null" to discard standard output and ' +
        '"2>&1" to merge error output into standard output.' + LineEnding +
        '- Use PowerShell comparison operators such as -eq, -ne, -lt, -gt, -like and -match. ' +
        'Do not use CMD or Bash conditional syntax.' + LineEnding +
        '- Use double quotes for expandable strings and single quotes for literal strings. ' +
        'Use backticks only for PowerShell escaping when necessary.' + LineEnding +
        '- Do not use Bash loops, Unix command substitution or /dev/null.' + LineEnding +
        '- Use Windows paths and PowerShell syntax. Do not assume CMD or Unix syntax.' + LineEnding +
        '- PowerShell pipelines pass objects, not plain text. Use cmdlets to filter, ' +
        'transform and format pipeline data.' + LineEnding +
        '- If an operation requires a Unix-only utility, use a native PowerShell alternative ' + 'or another available tool.';

    else
      Result := Result + '- SHELL: Windows command interpreter. Use only syntax and commands supported ' +
        'by the configured shell.' + LineEnding + '- Do not assume PowerShell, Bash or Unix utilities are available.' +
        LineEnding + '- Do not mix syntax from different shells. Verify command names, options and ' +
        'operators before execution.' + LineEnding;
  end;
  {$ELSE}
  Result := Result +
    '- SHELL: Unix shell. Use syntax supported by the configured shell.' + LineEnding +
    '- Use native Unix commands such as ls, cd, cp, mv, rm, mkdir, rmdir, cat, grep, ' +
    'find, sort and sed when available.' + LineEnding +
    '- Use "$variable" for variables and "$variable=value" only when supported. ' +
    'Follow the selected shell syntax for assignments.' + LineEnding +
    '- Use ";", "&&" and "||" for command chaining according to their semantics.' + LineEnding +
    '- Use pipes "|" and redirections such as ">", ">>", "2>" and "2>&1". ' +
    'Use "/dev/null" to discard output.' + LineEnding +
    '- Use single or double quotes according to the required variable expansion ' +
    'and shell rules.' + LineEnding +
    '- Do not use Windows CMD commands, CMD variable syntax or PowerShell operators.' + LineEnding +
    '- Use the actual workspace path. Verify directories and executables before use.' + LineEnding;
  {$ENDIF}
end;

function TCustomOllamaAgent.BuildSystemPromptState(ASendTools: boolean): string;
const
  MAX_AGENTS_BYTES = 16384;
var
  ToolList, BaseToolList, DisabledToolList, ShellDesc: string;
  AgentsPath, AgentsContent, SkillsCatalog: string;
  ToolNames, DisabledNames: TStringList;
  EffectiveFeatures: TAgentFeatures;
  StateObj: TJSONObject;
  HasFileTools, HasExecCommand, HasSkills: boolean;
  I: integer;
begin
  EffectiveFeatures := GetEffectiveFeatures;

  ToolList := 'none';
  BaseToolList := 'none';
  DisabledToolList := 'none';

  if ASendTools then
  begin
    BaseToolList := BuildToolsNames;

    ToolNames := TStringList.Create;
    DisabledNames := TStringList.Create;
    try
      ToolNames.CaseSensitive := False;
      DisabledNames.CaseSensitive := False;

      ToolNames.CommaText := BaseToolList;
      DisabledNames.CommaText := BuildDisabledToolsNames;

      // Remove restricted tools from the available tools list
      for I := ToolNames.Count - 1 downto 0 do
        if DisabledNames.IndexOf(ToolNames[I]) >= 0 then
          ToolNames.Delete(I);

      ToolList := ToolNames.CommaText;
      DisabledToolList := DisabledNames.CommaText;
    finally
      DisabledNames.Free;
      ToolNames.Free;
    end;
  end;

  HasFileTools := ASendTools and (afFileTools in EffectiveFeatures);
  HasExecCommand := ASendTools and (afExecCommand in EffectiveFeatures);
  HasSkills := ASendTools and (afSkills in EffectiveFeatures);

  ShellDesc := string.Empty;
  if HasExecCommand then
  begin
    ShellDesc := Trim(FExecShellInfo);

    if ShellDesc = string.Empty then
    begin
      {$IFDEF WINDOWS}
      ShellDesc := 'cmd.exe';
      {$ELSE}
      ShellDesc := '/bin/sh';
      {$ENDIF}
    end;
  end;

  AgentsContent := string.Empty;
  if HasFileTools and FLoadAgentsMd then
  begin
    AgentsPath := IncludeTrailingPathDelimiter(GetEffectiveRootPath) + FAgentsFileName;

    if FileExists(AgentsPath) and ReadTextFileSafe(AgentsPath, AgentsContent) then
    begin
      AgentsContent := TrimRight(AgentsContent);

      if Length(AgentsContent) > MAX_AGENTS_BYTES then
        AgentsContent := Copy(AgentsContent, 1, MAX_AGENTS_BYTES) + LineEnding + '[... truncated at ' +
          IntToStr(MAX_AGENTS_BYTES) + ' bytes]';
    end
    else
      AgentsContent := string.Empty;
  end;

  SkillsCatalog := string.Empty;
  if HasSkills and Assigned(FSkillsManager) then
    SkillsCatalog := FSkillsManager.Catalog;

  StateObj := TJSONObject.Create;
  try
    // Store only mutable environment values, not the complete system prompt
    StateObj.Add('schema_version', '1');
    StateObj.Add('workspace_root', GetEffectiveRootPath);
    StateObj.Add('model', FModelName);
    StateObj.Add('mode', AgentModeToString(Mode));
    StateObj.Add('tools_enabled', BoolToStr(ASendTools, True));
    StateObj.Add('available_tools', ToolList);
    StateObj.Add('disabled_tools', DisabledToolList);
    StateObj.Add('exec_shell', ShellDesc);

    // Keep the original prompt template so placeholder changes do not duplicate it
    StateObj.Add('base_system_instructions', string(FSystemPrompt));

    StateObj.Add('project_name', FProjectName);
    StateObj.Add('project_prompt', FProjectPrompt);

    if Assigned(FActiveChat) then
    begin
      StateObj.Add('chat_name', FActiveChat.Name);
      StateObj.Add('chat_prompt', FActiveChat.ChatPrompt);
    end
    else
    begin
      StateObj.Add('chat_name', string.Empty);
      StateObj.Add('chat_prompt', string.Empty);
    end;

    StateObj.Add('agents_enabled', BoolToStr(HasFileTools and FLoadAgentsMd, True));
    StateObj.Add('agents_file', FAgentsFileName);
    StateObj.Add('agents_content', AgentsContent);

    StateObj.Add('skills_enabled', BoolToStr(HasSkills, True));
    StateObj.Add('skills_catalog', SkillsCatalog);

    Result := StateObj.AsJSON;
  finally
    StateObj.Free;
  end;
end;

function TCustomOllamaAgent.BuildSystemPrompt(ASendTools: boolean): string;
const
  MAX_AGENTS_BYTES = 16384;
var
  ToolList, PlatformName, EnvironmentBlock, ShellDesc: string;
  AgentsPath, AgentsContent: string;
  HasTools, HasFileTools, HasExecCommand: boolean;
  SkillsCatalog: string;
  EffectiveFeatures: TAgentFeatures;
  HasSkills: boolean;
begin
  // Determine the capabilities available in this request
  ToolList := string.Empty;
  if ASendTools then
    ToolList := BuildToolsNames;

  HasTools := ASendTools and (ToolList <> string.Empty);

  if not HasTools then
    ToolList := 'none';

  EffectiveFeatures := GetEffectiveFeatures;
  HasFileTools := HasTools and (afFileTools in EffectiveFeatures);
  HasExecCommand := HasTools and (afExecCommand in EffectiveFeatures);
  HasSkills := HasTools and (afSkills in EffectiveFeatures);

  // Resolve user-provided placeholders first
  Result := string(FSystemPrompt);
  Result := StringReplace(Result, '{path}', GetEffectiveRootPath, [rfReplaceAll]);
  Result := StringReplace(Result, '{model}', FModelName, [rfReplaceAll]);
  Result := StringReplace(Result, '{project}', FProjectName, [rfReplaceAll]);

  if Assigned(FActiveChat) then
    Result := StringReplace(Result, '{chat}', FActiveChat.Name, [rfReplaceAll])
  else
    Result := StringReplace(Result, '{chat}', string.Empty, [rfReplaceAll]);

  Result := StringReplace(Result, '{tools}', ToolList, [rfReplaceAll]);
  Result := TrimRight(Result);

  // Append project context and specific system instructions
  if FProjectName <> string.Empty then
  begin
    if Result <> string.Empty then
      Result := Result + LineEnding + LineEnding;

    Result := Result + 'You are currently working in project "' + FProjectName + '".';

    if Trim(FProjectPrompt) <> string.Empty then
      Result := Result + LineEnding + LineEnding + FProjectPrompt;
  end;

  // Append chat context and specific system instructions
  if Assigned(FActiveChat) then
  begin
    if Result <> string.Empty then
      Result := Result + LineEnding + LineEnding;

    Result := Result + 'This conversation takes place in chat "' + FActiveChat.Name + '".';

    if Trim(FActiveChat.ChatPrompt) <> string.Empty then
      Result := Result + LineEnding + LineEnding + FActiveChat.ChatPrompt;
  end;

  // Add static mode workflow instructions
  if Mode = amTalk then
  begin
    if Result <> string.Empty then
      Result := Result + #10#10;

    Result := Result + 'Talk mode instructions:' + LineEnding +
      '- Focus on natural conversation and answering the user''s questions.' + LineEnding +
      '- Use available web tools to search for information and retrieve web pages when useful.' + LineEnding +
      '- Use interactive tools to ask the user questions or suggest text when appropriate.' + LineEnding +
      '- You may call tools multiple times and use their results to refine your answer.' + LineEnding +
      '- Use tools only when they provide relevant information or improve the response.' + LineEnding +
      '- Do not inspect or modify files, execute commands, use Git or perform task automation.' + LineEnding +
      '- Do not create or execute plans.' + LineEnding + '- Always provide a natural response based on the available information.';
  end
  else if Mode = amPlan then
  begin
    if Result <> string.Empty then
      Result := Result + #10#10;

    Result := Result + 'Planning mode instructions:' + LineEnding + '- Understand the request and identify the required work.' +
      LineEnding + '- If essential information is missing, use ask_user before submitting the plan.' +
      LineEnding + '- Create a clear, ordered plan with small, independently verifiable steps.' + LineEnding +
      '- Group related work into parent steps and use substeps for executable tasks.' + LineEnding +
      '- When processing multiple files, create a separate substep for each file when practical.' + LineEnding +
      '- Do not combine many independent operations into one large step.' + LineEnding +
      '- A parent step containing substeps is a grouping, not an executable task.' + LineEnding +
      '- Never execute planned work before submitting the plan.' + LineEnding +
      '- Submit the plan using submit_plan. Do not merely describe it in text.' + LineEnding +
      '- The configured tool schema remains unchanged unless the application configuration changes.' +
      LineEnding + '- Follow the authoritative plan state and current task provided in separate system messages.' +
      LineEnding + '- Do not claim completion until all plan steps and substeps are completed.';
  end
  else if Mode = amInterview then
  begin
    if Result <> string.Empty then
      Result := Result + #10#10;

    Result := Result + 'Interview mode instructions:' + LineEnding +
      '- Understand the request and identify all information required to complete it.' + LineEnding +
      '- Create an ordered plan of questions that must be answered before execution.' + LineEnding +
      '- Each executable plan step must represent one question to the user.' + LineEnding +
      '- Avoid redundant questions and group related information logically.' + LineEnding +
      '- Submit the complete question plan before asking any questions.' + LineEnding +
      '- Submit the question plan using submit_plan.' + LineEnding +
      '- During the interview, ask exactly one question at a time using ask_user.' + LineEnding +
      '- Ask the question from the current plan step. Do not skip or reorder questions.' + LineEnding +
      '- The user may request plan changes at any time. Apply them using update_plan.' + LineEnding +
      '- Do not execute tasks, inspect files or use other tools during the interview.' + LineEnding +
      '- The application automatically advances the plan after receiving an answer.' + LineEnding +
      '- After all questions are answered, execute the original request using all collected answers.' +
      LineEnding + '- Do not ask questions again when their answers are already available in the conversation.';
  end;

  // Platform identity is compiled in, not guessed at runtime
  {$IFDEF WINDOWS}
  PlatformName := 'Windows';
  {$ELSE}
  {$IFDEF LINUX}
  PlatformName := 'Linux';
  {$ELSE}
  {$IFDEF DARWIN}
  PlatformName := 'macOS';
  {$ELSE}
  PlatformName := 'Unix-like';
  {$ENDIF}
  {$ENDIF}
  {$ENDIF}

  // Append environment facts the model can rely on
  EnvironmentBlock :=
    'Environment facts:' + LineEnding + '- Platform: ' + PlatformName + LineEnding + '- Path delimiter: "' +
    PathDelim + '"' + LineEnding + '- Workspace root: ' + GetEffectiveRootPath + LineEnding +
    '- The workspace root may change during the session. Re-check file existence ' +
    'after directory changes; previous results may be stale.' + LineEnding;

  // Add file tool usage rules only when file tools are available
  if HasFileTools then
    EnvironmentBlock := EnvironmentBlock + '- Prefer built-in file tools for listing, searching, reading and editing. ' +
      'Use shell commands only when necessary or when the tools cannot perform the operation.' + LineEnding +
      '- Do not use shell commands instead of list_files, glob, grep, open_file or edit_file ' +
      'when those tools provide the required functionality.' + LineEnding +
      '- File tool paths are relative to the workspace root, never absolute paths.' + LineEnding +
      '- Do not redirect listing or search output to files with ">". Use list_files, glob or grep; ' +
      'they return results directly without polluting the workspace.' + LineEnding;

  // Resolve the configured shell
  if Trim(FExecShellInfo) <> string.Empty then
    ShellDesc := Trim(FExecShellInfo)
  else
  begin
    {$IFDEF WINDOWS}
    ShellDesc := 'cmd.exe';
    {$ELSE}
    ShellDesc := '/bin/sh';
    {$ENDIF}
  end;

  // Add shell information only when exec_command is available
  if HasExecCommand then
    EnvironmentBlock := EnvironmentBlock + BuildExecShellInstructions(ShellDesc);

  if Result <> string.Empty then
    Result := Result + #10#10;

  Result := Result + EnvironmentBlock;

  // Encourage batching independent tool calls in a single response
  if HasTools then
    Result := Result + LineEnding + 'Tool execution rules:' + LineEnding +
      '- When multiple independent tools are needed, call them together in one response ' +
      'using multiple tool_calls.' + LineEnding +
      '- Do not call independent tools one at a time or wait for one result before requesting another.' +
      LineEnding + '- For example, when searching files and listing a directory, request both tools together.' +
      LineEnding + '- Only batch operations that do not depend on each other or modify the same resources.' +
      LineEnding + '- Do not batch dependent operations. Wait for the required result before calling the next tool.' +
      LineEnding + '- The agent executes eligible independent tool calls concurrently.';

  // Append the workspace root instruction file when file tools are available
  if HasFileTools and FLoadAgentsMd then
  begin
    AgentsPath := IncludeTrailingPathDelimiter(GetEffectiveRootPath) + FAgentsFileName;

    if FileExists(AgentsPath) then
    begin
      if ReadTextFileSafe(AgentsPath, AgentsContent) then
      begin
        AgentsContent := TrimRight(AgentsContent);

        if Length(AgentsContent) > MAX_AGENTS_BYTES then
          AgentsContent := Copy(AgentsContent, 1, MAX_AGENTS_BYTES) + LineEnding + '[... truncated at ' +
            IntToStr(MAX_AGENTS_BYTES) + ' bytes]';

        if AgentsContent <> string.Empty then
        begin
          Result := Result + #10#10 + 'Project instructions from ' + FAgentsFileName + ':' + LineEnding + AgentsContent;

          LogLine(Format('Loaded %s, %d bytes', [FAgentsFileName, Length(AgentsContent)]));
        end;
      end;
    end;

    Result := Result + #10 + 'Subdirectories may have their own ' + FAgentsFileName +
      '. Use open_agents_md with a path to load the local rules before editing files there.';
  end;

  // Append authoritative tool availability information
  if not HasTools then
    Result := Result + #10 + 'IMPORTANT: no external tools are available in this request. ' +
      'You cannot run shell commands, read or write files, list directories, ' +
      'search the workspace, access the internet or call external functions. ' +
      'If the user asks for such actions, explain that the required tools are unavailable.'
  else
    Result := Result + #10 + 'IMPORTANT: the only tools currently available are: ' + ToolList + '. ' +
      'Do not claim access to any tool that is not in this list. ' +
      'If the user asks for an action that requires an unavailable tool, ' + 'explain that the tool is not enabled.';

  // Enforce file reading strategy only when the corresponding tools are available
  if HasFileTools and (Pos('open_file', ToolList) > 0) then
    Result := Result + #10 + 'Use open_file to read files. For large files, read only the required line ranges ' +
      'using start_line with end_line or line_count. ' +
      'When a full-file read returns a truncation notice, continue reading with open_file ' +
      'using start_line and end_line or line_count. ' +
      'Do not give up on large files; read them in sections until you have the content you need. ' +
      'Read the entire file only when its full contents are needed.';

  // Add instructions for the input suggestion tool
  if HasTools and (Pos('suggest_input', ',' + ToolList + ',') > 0) then
    Result := Result + #10#10 + 'Input suggestion instructions:' + LineEnding +
      '- When the user asks for a command or ready-to-use text, use suggest_input.' + LineEnding +
      '- For commands, use only the configured shell: ' + ShellDesc + '. Never provide alternatives for other shells.' +
      LineEnding + '- Each suggest_input call replaces the previous suggestion. Only the last suggestion ' +
      'remains in the input field.' + LineEnding + '- Do not print the suggested text in your response.';

  // Include the initial skills catalog
  if HasSkills then
  begin
    SkillsCatalog := FSkillsManager.Catalog;

    Result := Result + LineEnding + LineEnding + 'Agent Skills:' + LineEnding;

    if SkillsCatalog <> string.Empty then
      Result := Result + 'Installed skills:' + LineEnding + SkillsCatalog
    else
      Result := Result + 'No skills are currently installed.' + LineEnding;

    Result := Result + 'Skill usage rules:' + LineEnding + '- For specialized tasks, search for relevant skills before starting work.'
      + LineEnding + '- This includes programming, code review, languages, frameworks, libraries, ' +
      'technologies and specialized workflows.' + LineEnding +
      '- Do not skip skill search just because you already know how to perform the task.' + LineEnding +
      '- Use skill_search with the actual technology and task to find relevant skills.' + LineEnding +
      '- If a relevant skill is not installed, use skill_fetch with its exact ID from skill_search.' +
      LineEnding + '- Load every relevant installed skill using load_skill before performing the task.' +
      LineEnding + '- You may load multiple skills when the task covers multiple domains.' + LineEnding +
      '- Follow the loaded instructions throughout the task.' + LineEnding +
      '- Use the resource parameter of load_skill to read additional files referenced by SKILL.md.' +
      LineEnding + '- If no relevant skill is found, proceed normally without repeated searches.';
  end;
end;

function TCustomOllamaAgent.BuildUserMessagePrelude(AIncludeContext: boolean): string;
var
  Data, StepsData, SubstepsData, NextSubstepsData: TJSONData;
  PlanObj, StepObj, SubstepObj, NextStepObj: TJSONObject;
  Steps, Substeps, NextSubsteps: TJSONArray;
  PlanStatus: string;
  CurrentIndex, CurrentSubstep: integer;
  I, J: integer;
  FutureTask: boolean;
  PlanText, TaskText: string;
begin
  Result := string.Empty;

  // Append host-supplied context
  if AIncludeContext and (Trim(FContextPrelude) <> string.Empty) then
    Result := Trim(FContextPrelude);

  // Planning instructions are relevant in planning modes
  if not (Mode in [amPlan, amInterview]) then
    Exit;

  PlanText := string.Empty;

  if not Assigned(FActiveChat) or FActiveChat.Plan.IsEmpty then
  begin
    if Mode = amInterview then
      PlanText :=
        'You are creating an interview question plan. ' +
        'Submit an ordered plan containing all questions required to complete the user request. ' +
        'Do not ask questions yet. Do not execute the task.'
    else
      PlanText :=
        'You are in the initial planning stage. The application has no execution plan yet. ' +
        'You MUST prioritize creating and submitting a complete execution plan using submit_plan. ' +
        'Ask the user for essential missing information using ask_user only when absolutely necessary. ' +
        'Do not execute any task before the plan is submitted. Do not merely describe the plan in text.';
  end
  else
  begin
    Data := nil;
    try
      Data := GetJSON(FActiveChat.Plan.ToJSON);

      if not (Data is TJSONObject) then
        Exit;

      PlanObj := TJSONObject(Data);
      PlanStatus := PlanObj.Get('status', string.Empty);

      if PlanStatus = 'completed' then
      begin
        if AIncludeContext then
          PlanText :=
            'The previous execution plan has been completed. You may submit a new plan using submit_plan when the user requests another task. The completed plan can be replaced with a new one.';

        if FActiveChat.Plan.ConsumeFinalization then
        begin
          if Mode = amInterview then
            PlanText :=
              'The interview is complete. All questions have been answered. ' +
              'Now execute the original user request using all answers collected in the conversation. ' +
              'Do not ask the interview questions again. Use the normal task tools as needed. ' +
              'Provide the final result after completing the requested work.'
          else
            PlanText :=
              'The execution plan is completed. Review the results of all steps and substeps and provide the user with a concise final answer. Do not execute additional plan steps.';
        end;
      end
      else
      begin
        StepsData := PlanObj.Find('steps');
        if not (StepsData is TJSONArray) then
          Exit;

        Steps := TJSONArray(StepsData);
        CurrentIndex := PlanObj.Get('current_step', -1);
        CurrentSubstep := PlanObj.Get('current_substep', -1);

        if (CurrentIndex < 0) or (CurrentIndex >= Steps.Count) then
          Exit;

        if Steps.Items[CurrentIndex].JSONType <> jtObject then
          Exit;

        StepObj := TJSONObject(Steps.Items[CurrentIndex]);
        SubstepsData := StepObj.Find('substeps');

        // Check whether any executable tasks remain after the current task
        FutureTask := False;

        if SubstepsData is TJSONArray then
        begin
          Substeps := TJSONArray(SubstepsData);

          for I := CurrentSubstep + 1 to Substeps.Count - 1 do
          begin
            if (Substeps.Items[I].JSONType = jtObject) and (TJSONObject(Substeps.Items[I]).Get('status', 'pending') <>
              'completed') then
              FutureTask := True;
          end;
        end;

        for I := CurrentIndex + 1 to Steps.Count - 1 do
        begin
          if Steps.Items[I].JSONType <> jtObject then
            Continue;

          NextStepObj := TJSONObject(Steps.Items[I]);
          NextSubstepsData := NextStepObj.Find('substeps');

          if (NextSubstepsData is TJSONArray) and (TJSONArray(NextSubstepsData).Count > 0) then
          begin
            NextSubsteps := TJSONArray(NextSubstepsData);

            for J := 0 to NextSubsteps.Count - 1 do
            begin
              if (NextSubsteps.Items[J].JSONType = jtObject) and
                (TJSONObject(NextSubsteps.Items[J]).Get('status', 'pending') <> 'completed') then
                FutureTask := True;
            end;
          end
          else if NextStepObj.Get('status', 'pending') <> 'completed' then
            FutureTask := True;
        end;

        if Mode = amInterview then
          PlanText :=
            'You are conducting an interview based on an approved plan. The application owns the plan state. ' +
            'Ask questions using ask_user, one question at a time. ' +
            'After each answer, evaluate whether the remaining plan still covers all information needed to complete the task. ' +
            'You may add, remove, reorder or rewrite questions using update_plan whenever the user''s answers make this necessary. ' +
            'Do not modify the plan unnecessarily or repeat questions that have already been answered. ' +
            'Do not execute the task during the interview or consider any step completed yourself. ' +
            'The application automatically completes the current step after receiving the user''s answer. ' +
            'Continue until all necessary information has been collected.'
        else
          PlanText :=
            'You are executing an approved plan. The application owns the plan state. ' +
            'Do not consider any step or substep completed until complete_step accepts it. ' +
            'The update_plan tool is only for changing the plan structure. It never completes or advances a task. ' +
            'Never use update_plan or a normal assistant response to mark a task as completed. ' +
            'Use complete_step for every executable task.';

        if (SubstepsData is TJSONArray) and (TJSONArray(SubstepsData).Count > 0) then
        begin
          Substeps := TJSONArray(SubstepsData);

          if (CurrentSubstep < 0) or (CurrentSubstep >= Substeps.Count) then
          begin
            PlanText := PlanText + LineEnding + 'The current parent step has substeps, but no active substep was found. ' +
              'Do not execute the parent step or any other task. Report this plan state problem.';
          end
          else if Substeps.Items[CurrentSubstep].JSONType = jtObject then
          begin
            SubstepObj := TJSONObject(Substeps.Items[CurrentSubstep]);

            PlanText := PlanText + LineEnding + 'Current parent step ' + IntToStr(CurrentIndex + 1) +
              ' of ' + IntToStr(Steps.Count) + ':';

            TaskText := StepObj.Get('id', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'Parent ID: ' + TaskText;

            TaskText := StepObj.Get('title', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'Parent title: ' + TaskText;

            TaskText := StepObj.Get('description', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'Parent description: ' + TaskText;

            PlanText := PlanText + LineEnding + LineEnding + 'Your current executable task is substep ' +
              IntToStr(CurrentSubstep + 1) + ' of ' + IntToStr(Substeps.Count) + ':';

            TaskText := SubstepObj.Get('id', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'ID: ' + TaskText;

            TaskText := SubstepObj.Get('title', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'Title: ' + TaskText;

            TaskText := SubstepObj.Get('description', string.Empty);
            if TaskText <> string.Empty then
              PlanText := PlanText + LineEnding + 'Description: ' + TaskText;

            if Mode = amInterview then
              PlanText := PlanText + LineEnding +
                'Ask the current question using ask_user. Do not execute the task or call complete_step. ' +
                'The application automatically completes this interview step after receiving the user''s answer.'
            else
              PlanText := PlanText + LineEnding +
                'Execute only this substep. The parent step is a grouping and must not be executed as a separate task. ' +
                'When this substep is actually completed, call complete_step with the substep ID and a concise result. ' +
                'Do not start another substep or parent step yourself. The application will provide it in the next request.';
          end;
        end
        else
        begin
          PlanText := PlanText + LineEnding + 'Your current executable task is step ' + IntToStr(CurrentIndex + 1) +
            ' of ' + IntToStr(Steps.Count) + ':';

          TaskText := StepObj.Get('id', string.Empty);
          if TaskText <> string.Empty then
            PlanText := PlanText + LineEnding + 'ID: ' + TaskText;

          TaskText := StepObj.Get('title', string.Empty);
          if TaskText <> string.Empty then
            PlanText := PlanText + LineEnding + 'Title: ' + TaskText;

          TaskText := StepObj.Get('description', string.Empty);
          if TaskText <> string.Empty then
            PlanText := PlanText + LineEnding + 'Description: ' + TaskText;

          if Mode = amInterview then
            PlanText := PlanText + LineEnding + 'Ask the current question using ask_user. Do not execute the task or call complete_step. '
              + 'The application automatically completes this interview step after receiving the user''s answer.'
          else
            PlanText := PlanText + LineEnding + 'Execute only this step. You may use the available tools as needed. ' +
              'When the step is actually completed, call complete_step with its ID and a concise result. ' +
              'Do not start the next step yourself. The application will provide it in the next request.';
        end;

        // Explicitly require completion of the final executable task
        if (Mode = amPlan) and not FutureTask then
          PlanText := PlanText + LineEnding + LineEnding +
            'IMPORTANT: This is the LAST unfinished executable item in the plan. ' +
            'After completing it, you MUST call the complete_step tool with this exact item ID and a concise result. ' +
            'A normal text response does NOT complete this item. Do not provide a final answer before complete_step succeeds.';
      end;
    finally
      Data.Free;
    end;
  end;

  if PlanText <> string.Empty then
  begin
    if Result <> string.Empty then
      Result := Result + LineEnding + LineEnding;

    Result := Result + PlanText;
  end;
end;

function TCustomOllamaAgent.BuildPlanInstruction: string;
begin
  Result := string.Empty;

  // Return the authoritative plan state in planning and interview modes
  if (Mode in [amPlan, amInterview]) and Assigned(FActiveChat) and not FActiveChat.Plan.IsEmpty then
    Result := FActiveChat.Plan.ToJSON;
end;

function TCustomOllamaAgent.BuildContinuationHistory(const AHistory: string): string;
var
  Data, CallsData, FuncData, ResultItem: TJSONData;
  Messages, NewMessages, Calls, NewCalls: TJSONArray;
  MessageObj, NewMessage, CallObj, FuncObj, ResultObj: TJSONObject;
  Registry: TAgentToolRegistry;
  Tool: TAgentTool;
  Role, ToolName: string;
  I, J, ResultIndex: integer;
  KeepCall: boolean;
begin
  Result := string.Empty;
  Data := nil;
  Registry := nil;
  NewMessages := TJSONArray.Create;

  try
    try
      Data := GetJSON(AHistory);
      if not (Data is TJSONArray) then
        Exit;

      Messages := TJSONArray(Data);

      Registry := TAgentToolRegistry.Create([afFileTools, afSkills], Self.AgentsFileName, Self.MaxToolOutputBytes,
        Self.SkillsOptions);

      I := 0;
      while I < Messages.Count do
      begin
        if not (Messages.Items[I] is TJSONObject) then
        begin
          Inc(I);
          Continue;
        end;

        MessageObj := TJSONObject(Messages.Items[I]);
        Role := MessageObj.Get('role', string.Empty);

        if Role = 'user' then
        begin
          // Exclude the internal context continuation instruction
          if MessageObj.Get('content', string.Empty) <> cAgentContextWarning then
          begin
            NewMessage := TJSONObject(MessageObj.Clone);
            NewMessage.Delete('_current_run');
            NewMessage.Delete('_plan_state');
            NewMessages.Add(NewMessage);
          end;

          Inc(I);
          Continue;
        end;

        if Role <> 'assistant' then
        begin
          Inc(I);
          Continue;
        end;

        CallsData := MessageObj.Find('tool_calls');

        if (CallsData = nil) or (CallsData.JSONType <> jtArray) then
        begin
          if MessageObj.Get('content', string.Empty) <> string.Empty then
          begin
            NewMessage := TJSONObject(MessageObj.Clone);
            NewMessage.Delete('thinking');
            NewMessage.Delete('_current_run');
            NewMessage.Delete('_plan_state');
            NewMessage.Delete('tool_calls');
            NewMessages.Add(NewMessage);
          end;

          Inc(I);
          Continue;
        end;

        Calls := TJSONArray(CallsData);
        NewCalls := TJSONArray.Create;

        // Preserve only file-writing operations and skill installation
        for J := 0 to Calls.Count - 1 do
        begin
          CallObj := Calls.Objects[J];
          if CallObj = nil then
            Continue;

          FuncData := CallObj.Find('function');
          if not (FuncData is TJSONObject) then
            Continue;

          FuncObj := TJSONObject(FuncData);
          ToolName := FuncObj.Get('name', string.Empty);
          ToolName := Registry.ResolveToolName(ToolName);
          Tool := Registry.FindTool(ToolName);

          KeepCall := Assigned(Tool) and (Tool.Kind in [atkApplyPatch, atkWriteFile, atkEditFile,
            atkInsertCode, atkReplaceRange, atkDeleteFile, atkMoveFile, atkCopyFile, atkCreateDirectory, atkSkillFetch]);

          ResultIndex := I + J + 1;

          // A tool call is copied only together with its matching result
          if KeepCall and (ResultIndex < Messages.Count) then
          begin
            ResultItem := Messages.Items[ResultIndex];

            if (ResultItem.JSONType = jtObject) and (TJSONObject(ResultItem).Get('role', string.Empty) = 'tool') then
              NewCalls.Add(CallObj.Clone);
          end;
        end;

        if (NewCalls.Count > 0) or (MessageObj.Get('content', string.Empty) <> string.Empty) then
        begin
          NewMessage := TJSONObject(MessageObj.Clone);
          NewMessage.Delete('thinking');
          NewMessage.Delete('_current_run');
          NewMessage.Delete('_plan_state');
          NewMessage.Delete('tool_calls');

          if NewCalls.Count > 0 then
            NewMessage.Add('tool_calls', NewCalls)
          else
            NewCalls.Free;

          NewMessages.Add(NewMessage);

          // Append the results corresponding to the preserved calls
          for J := 0 to Calls.Count - 1 do
          begin
            CallObj := Calls.Objects[J];
            if CallObj = nil then
              Continue;

            FuncData := CallObj.Find('function');
            if not (FuncData is TJSONObject) then
              Continue;

            FuncObj := TJSONObject(FuncData);
            ToolName := Registry.ResolveToolName(FuncObj.Get('name', string.Empty));
            Tool := Registry.FindTool(ToolName);

            KeepCall := Assigned(Tool) and (Tool.Kind in [atkApplyPatch, atkWriteFile, atkEditFile,
              atkInsertCode, atkReplaceRange, atkDeleteFile, atkMoveFile, atkCopyFile, atkCreateDirectory, atkSkillFetch]);

            ResultIndex := I + J + 1;

            if KeepCall and (ResultIndex < Messages.Count) then
            begin
              ResultItem := Messages.Items[ResultIndex];

              if (ResultItem.JSONType = jtObject) and (TJSONObject(ResultItem).Get('role', string.Empty) = 'tool') then
              begin
                ResultObj := TJSONObject(ResultItem.Clone);
                ResultObj.Delete('_current_run');
                NewMessages.Add(ResultObj);
              end;
            end;
          end;
        end
        else
          NewCalls.Free;

        // Skip the original tool results; they were handled above
        Inc(I, Calls.Count + 1);
      end;

      Result := NewMessages.AsJSON;
    except
      Result := string.Empty;
    end;
  finally
    Registry.Free;
    NewMessages.Free;
    Data.Free;
  end;
end;

function TCustomOllamaAgent.BuildSummarizedHistory(const AHistory: string): string;
var
  Data, CallsData, FuncData, ResultItem: TJSONData;
  Messages, NewMessages, Calls, NewCalls: TJSONArray;
  MessageObj, NewMessage, CallObj, FuncObj, ResultObj: TJSONObject;
  Registry: TAgentToolRegistry;
  Tool: TAgentTool;
  Role, ToolName: string;
  I, J, ResultIndex: integer;
  KeepCall: boolean;
begin
  Result := string.Empty;
  Data := nil;
  Registry := nil;
  NewMessages := TJSONArray.Create;

  try
    try
      Data := GetJSON(AHistory);
      if not (Data is TJSONArray) then
        Exit;

      Messages := TJSONArray(Data);

      Registry := TAgentToolRegistry.Create([afFileTools, afSkills], Self.AgentsFileName, Self.MaxToolOutputBytes,
        Self.SkillsOptions);

      I := 0;
      while I < Messages.Count do
      begin
        if not (Messages.Items[I] is TJSONObject) then
        begin
          Inc(I);
          Continue;
        end;

        MessageObj := TJSONObject(Messages.Items[I]);
        Role := MessageObj.Get('role', string.Empty);

        // Preserve the initial system prompt and all subsequent system updates
        if Role = 'system' then
        begin
          NewMessage := TJSONObject(MessageObj.Clone);
          NewMessage.Delete('_current_run');
          NewMessage.Delete('_plan_state');
          NewMessages.Add(NewMessage);

          Inc(I);
          Continue;
        end;

        if Role = 'user' then
        begin
          // Exclude the internal context warning
          if MessageObj.Get('content', string.Empty) <> cAgentContextWarning then
          begin
            NewMessage := TJSONObject(MessageObj.Clone);
            NewMessage.Delete('_current_run');
            NewMessage.Delete('_plan_state');
            NewMessages.Add(NewMessage);
          end;

          Inc(I);
          Continue;
        end;

        if Role <> 'assistant' then
        begin
          Inc(I);
          Continue;
        end;

        CallsData := MessageObj.Find('tool_calls');

        if (CallsData = nil) or (CallsData.JSONType <> jtArray) then
        begin
          if MessageObj.Get('content', string.Empty) <> string.Empty then
          begin
            NewMessage := TJSONObject(MessageObj.Clone);
            NewMessage.Delete('thinking');
            NewMessage.Delete('_current_run');
            NewMessage.Delete('_plan_state');
            NewMessage.Delete('tool_calls');
            NewMessages.Add(NewMessage);
          end;

          Inc(I);
          Continue;
        end;

        Calls := TJSONArray(CallsData);
        NewCalls := TJSONArray.Create;

        // Preserve only file-writing operations and skill installation
        for J := 0 to Calls.Count - 1 do
        begin
          CallObj := Calls.Objects[J];
          if CallObj = nil then
            Continue;

          FuncData := CallObj.Find('function');
          if not (FuncData is TJSONObject) then
            Continue;

          FuncObj := TJSONObject(FuncData);
          ToolName := Registry.ResolveToolName(FuncObj.Get('name', string.Empty));
          Tool := Registry.FindTool(ToolName);

          KeepCall := Assigned(Tool) and (Tool.Kind in [atkApplyPatch, atkWriteFile, atkEditFile,
            atkInsertCode, atkReplaceRange, atkDeleteFile, atkMoveFile, atkCopyFile, atkCreateDirectory, atkSkillFetch]);

          ResultIndex := I + J + 1;

          // A tool call is copied only together with its matching result
          if KeepCall and (ResultIndex < Messages.Count) then
          begin
            ResultItem := Messages.Items[ResultIndex];

            if (ResultItem.JSONType = jtObject) and (TJSONObject(ResultItem).Get('role', string.Empty) = 'tool') then
              NewCalls.Add(CallObj.Clone);
          end;
        end;

        if (NewCalls.Count > 0) or (MessageObj.Get('content', string.Empty) <> string.Empty) then
        begin
          NewMessage := TJSONObject(MessageObj.Clone);
          NewMessage.Delete('thinking');
          NewMessage.Delete('_current_run');
          NewMessage.Delete('_plan_state');
          NewMessage.Delete('tool_calls');

          if NewCalls.Count > 0 then
            NewMessage.Add('tool_calls', NewCalls)
          else
            NewCalls.Free;

          NewMessages.Add(NewMessage);

          // Append the results corresponding to the preserved calls
          for J := 0 to Calls.Count - 1 do
          begin
            CallObj := Calls.Objects[J];
            if CallObj = nil then
              Continue;

            FuncData := CallObj.Find('function');
            if not (FuncData is TJSONObject) then
              Continue;

            FuncObj := TJSONObject(FuncData);
            ToolName := Registry.ResolveToolName(FuncObj.Get('name', string.Empty));
            Tool := Registry.FindTool(ToolName);

            KeepCall := Assigned(Tool) and (Tool.Kind in [atkApplyPatch, atkWriteFile, atkEditFile,
              atkInsertCode, atkReplaceRange, atkDeleteFile, atkMoveFile, atkCopyFile, atkCreateDirectory, atkSkillFetch]);

            ResultIndex := I + J + 1;

            if KeepCall and (ResultIndex < Messages.Count) then
            begin
              ResultItem := Messages.Items[ResultIndex];

              if (ResultItem.JSONType = jtObject) and (TJSONObject(ResultItem).Get('role', string.Empty) = 'tool') then
              begin
                ResultObj := TJSONObject(ResultItem.Clone);
                ResultObj.Delete('_current_run');
                NewMessages.Add(ResultObj);
              end;
            end;
          end;
        end
        else
          NewCalls.Free;

        // Skip the original tool results; they were handled above
        Inc(I, Calls.Count + 1);
      end;

      Result := NewMessages.AsJSON;
    except
      Result := string.Empty;
    end;
  finally
    Registry.Free;
    NewMessages.Free;
    Data.Free;
  end;
end;

procedure TCustomOllamaAgent.RefreshContextInfo(AQueryOllama: boolean = True);
var
  ResolvedCtx: int64;
begin
  if not Assigned(FOllamaManager) then
  begin
    if AQueryOllama then
      FContextTotal := 0;
    Exit;
  end;

  if FOllamaManager.NumCtx > 0 then
  begin
    FContextTotal := FOllamaManager.NumCtx;
    Exit;
  end;

  // Keep the current value when querying Ollama is disabled
  if not AQueryOllama then
    Exit;

  FContextTotal := 0;

  if Trim(FModelName) = '' then
    Exit;

  ResolvedCtx := FOllamaManager.GetModelContextLength(FModelName);
  if ResolvedCtx > 0 then
    FContextTotal := ResolvedCtx;
end;

procedure TCustomOllamaAgent.ResetUsage;
begin
  // Only usage is reset, context total comes from model and stays unchanged
  FContextUsed := 0;
  FRunContextCheckpoint := 0;
  if Assigned(FOllamaManager) then
    FOllamaManager.ResetUsage;
end;

function TCustomOllamaAgent.ExecuteCommand(const ACommand, AShell: string; out AExitCode: integer; ATimeoutMs: integer): string;
var
  Process: TProcess;
  Buffer: TProcessBuffer;
  RawData, Captured, Tmp: rawbytestring;
  StartTime: TDateTime;
  EffectiveTimeout: integer;
  HitLimit: boolean;
  ShellFamily: TShellFamily;
  WorkingDirectory: string;
  {$IFDEF WINDOWS}
  HasMultipleLines: boolean;
  ScriptFileName: string;
  TempFileName: string;
  CwdFileName: string;
  CwdPath: string;
  {$ENDIF}

  procedure AppendAndCheck(const AData: rawbytestring);
  begin
    if HitLimit or (Length(AData) = 0) then
      Exit;

    Captured := Captured + AData;
    if Length(Captured) > FMaxToolOutputBytes then
    begin
      SetLength(Captured, FMaxToolOutputBytes);
      Captured := Captured + #13#10 + '[output truncated at ' + IntToStr(FMaxToolOutputBytes) + ' bytes]' + #13#10;
      HitLimit := True;
    end;
  end;

  procedure TerminateProcessTree;
  {$IFDEF WINDOWS}
  var
    Killer: TProcess;
  {$ENDIF}
  begin
    {$IFDEF WINDOWS}
    Killer := TProcess.Create(nil);
    try
      Killer.Executable := 'taskkill.exe';
      Killer.Parameters.Add('/PID');
      Killer.Parameters.Add(IntToStr(Process.ProcessID));
      Killer.Parameters.Add('/T');
      Killer.Parameters.Add('/F');
      Killer.Options := [poNoConsole];
      Killer.Execute;
      Killer.WaitOnExit;
    finally
      Killer.Free;
    end;

    if Process.Running then
      Process.Terminate(1);
    {$ELSE}
    {$IFDEF UNIX}
    if fpKill(-LongInt(Process.ProcessID), SIGKILL) <> 0 then
      Process.Terminate(1);
    {$ELSE}
    Process.Terminate(1);
    {$ENDIF}
    {$ENDIF}
  end;

  procedure ReadAvailable(AStream: TStream; AAvailable: longint);
  var
    ReadCount: integer;
  begin
    if HitLimit or (AAvailable <= 0) then
      Exit;

    ReadCount := AAvailable;
    if ReadCount > SizeOf(Buffer) then
      ReadCount := SizeOf(Buffer);

    ReadCount := AStream.Read(Buffer[0], ReadCount);
    if ReadCount > 0 then
    begin
      SetLength(RawData, ReadCount);
      Move(Buffer[0], RawData[1], ReadCount);
      AppendAndCheck(RawData);
    end;
  end;

begin
  Result := string.Empty;
  RawData := string.Empty;
  AExitCode := -1;
  Buffer := Default(TProcessBuffer);

  if ACommand = string.Empty then
    Exit;

  if ATimeoutMs < 0 then
    EffectiveTimeout := FExecCommandTimeout
  else
    EffectiveTimeout := ATimeoutMs;

  Captured := string.Empty;
  HitLimit := False;

  {$IFDEF WINDOWS}
  HasMultipleLines := (Pos(#10, ACommand) > 0) or (Pos(#13, ACommand) > 0);
  ScriptFileName := string.Empty;
  TempFileName := string.Empty;
  CwdFileName := string.Empty;
  {$ENDIF}

  WorkingDirectory := GetEffectiveRootPath;
  if (WorkingDirectory = string.Empty) or not DirectoryExists(WorkingDirectory) then
    WorkingDirectory := GetCurrentDir;

  Process := TProcess.Create(nil);
  try
    {$IFDEF UNIX}
    Process.Executable := 'setsid';
    Process.Parameters.Add(ResolveExecShell(AShell));
    {$ELSE}
    Process.Executable := ResolveExecShell(AShell);
    {$ENDIF}

    ShellFamily := DetectShellFamily(ResolveExecShell(AShell));

    {$IFDEF WINDOWS}
    case ShellFamily of
      sfCmd:
      begin
        Process.Parameters.Add('/c');

        if HasMultipleLines then
        begin
          CreateCmdBatchScript(ACommand, TempFileName, ScriptFileName, CwdFileName);
          Process.Parameters.Add('"' + ScriptFileName + '"');
        end
        else if SameText(Trim(ACommand), 'pwd') then
          Process.Parameters.Add('cd')
        else
          Process.Parameters.Add(ACommand);
      end;

      sfPowerShell:
      begin
        if HasMultipleLines then
        begin
          CreatePowerShellScript(ACommand, TempFileName, ScriptFileName, CwdFileName);
          Process.Parameters.Add('-NoProfile');
          Process.Parameters.Add('-ExecutionPolicy');
          Process.Parameters.Add('Bypass');
          Process.Parameters.Add('-File');
          Process.Parameters.Add(ScriptFileName);
        end
        else
        begin
          Process.Parameters.Add('-NoProfile');
          Process.Parameters.Add('-ExecutionPolicy');
          Process.Parameters.Add('Bypass');
          Process.Parameters.Add('-EncodedCommand');
          Process.Parameters.Add(EncodePowerShellCommand('$utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false; ' +
            '[Console]::OutputEncoding = $utf8; $OutputEncoding = $utf8; ' + ACommand));
        end;
      end;

      sfUnix:
      begin
        Process.Parameters.Add('-c');
        Process.Parameters.Add(ACommand);
      end;

      else
        Process.Parameters.Add(ACommand);
    end;
    {$ELSE}
    if ShellFamily = sfUnix then
    begin
      Process.Parameters.Add('-c');
      Process.Parameters.Add(ACommand);
    end
    else
      Process.Parameters.Add(ACommand);
    {$ENDIF}

    Process.Options := [poUsePipes, poNoConsole];
    Process.CurrentDirectory := WorkingDirectory;
    Process.Execute;
    StartTime := Now;

    while Process.Running do
    begin
      if HitLimit then
      begin
        TerminateProcessTree;
        Break;
      end;

      if (EffectiveTimeout > 0) and (MilliSecondsBetween(Now, StartTime) >= EffectiveTimeout) then
      begin
        TerminateProcessTree;
        AppendAndCheck(#13#10 + '[timeout after ' + IntToStr(EffectiveTimeout) + ' ms]' + #13#10);
        Break;
      end;

      ReadAvailable(Process.Output, Process.Output.NumBytesAvailable);
      ReadAvailable(Process.Stderr, Process.Stderr.NumBytesAvailable);
      Sleep(10);
    end;

    while (not HitLimit) and (Process.Output.NumBytesAvailable > 0) do
      ReadAvailable(Process.Output, Process.Output.NumBytesAvailable);

    while (not HitLimit) and (Process.Stderr.NumBytesAvailable > 0) do
      ReadAvailable(Process.Stderr, Process.Stderr.NumBytesAvailable);

    {$IFDEF WINDOWS}
    if HasMultipleLines and (CwdFileName <> string.Empty) and FileExists(CwdFileName) then
    begin
      CwdPath := Trim(ReadAgentSmallTextFile(CwdFileName));
      if DirectoryExists(CwdPath) then
        SetRootPath(CwdPath);
    end;
    {$ENDIF}

    AExitCode := Process.ExitStatus;
    Tmp := Captured;

    if not Tmp.IsValidUTF8 then
    begin
      {$IFDEF WINDOWS}
      SetCodePage(Tmp, GetOEMCP, False);
      {$ELSE}
      SetCodePage(Tmp, DefaultSystemCodePage, False);
      {$ENDIF}
      SetCodePage(Tmp, CP_UTF8, True);
    end;

    Result := string(Tmp);
  finally
    Process.Free;
    {$IFDEF WINDOWS}
    if (ScriptFileName <> string.Empty) and FileExists(ScriptFileName) then
      SysUtils.DeleteFile(ScriptFileName);
    if (TempFileName <> string.Empty) and FileExists(TempFileName) then
      SysUtils.DeleteFile(TempFileName);
    if (CwdFileName <> string.Empty) and FileExists(CwdFileName) then
      SysUtils.DeleteFile(CwdFileName);
    {$ENDIF}
  end;
end;

function TCustomOllamaAgent.GetContextPercent: integer;
begin
  if (FContextTotal > 0) and (FContextUsed > 0) then
  begin
    Result := Round(FContextUsed * 100.0 / FContextTotal);
    if Result > 100 then
      Result := 100;
  end
  else
    Result := 0;
end;

function TCustomOllamaAgent.GetContextUsedK: integer;
begin
  // Shown as KB in prompt, means thousands of tokens
  Result := (FContextUsed + 500) div 1000;
end;

function TCustomOllamaAgent.GetContextTotalK: integer;
begin
  // Shown as KB in prompt, means thousands of tokens
  Result := FContextTotal div 1000;
end;

procedure TCustomOllamaAgent.SetExecCommandTimeout(AValue: integer);
begin
  if AValue < 0 then
    AValue := 0;
  FExecCommandTimeout := AValue;
end;

procedure TCustomOllamaAgent.SetMaxToolOutputBytes(AValue: integer);
const
  MAX_TOOL_OUTPUT_BYTES = 16 * 1024 * 1024;
begin
  if AValue < 1 then
    AValue := 1;
  if AValue > MAX_TOOL_OUTPUT_BYTES then
    AValue := MAX_TOOL_OUTPUT_BYTES;
  FMaxToolOutputBytes := AValue;
end;

procedure TCustomOllamaAgent.SetPreviewLimit(AValue: integer);
begin
  if (AValue > 0) and (AValue < 5) then
    AValue := 5;
  if AValue < 0 then
    AValue := 0;
  FPreviewLimit := AValue;
end;

procedure TCustomOllamaAgent.SetDisabledTools(const AValue: TStringList);
begin
  if AValue <> nil then
    FDisabledTools.Assign(AValue);
end;

procedure TCustomOllamaAgent.SetAppName(const AValue: string);
begin
  if FAppName = AValue then
    Exit;

  FAppName := AValue;

  if (FAppName <> string.Empty) and Assigned(FSkillsManager) then
    FSkillsManager.Path := IncludeTrailingPathDelimiter(ExtractFilePath(TOS.GetSettingsDirectory(FAppName))) + 'skills';
end;

procedure TCustomOllamaAgent.SetModelName(const AValue: string);
begin
  if FModelName = AValue then
    Exit;

  FModelName := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetSystemPrompt(const AValue: string);
begin
  if FSystemPrompt = AValue then
    Exit;

  FSystemPrompt := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetProjectName(const AValue: string);
begin
  if FProjectName = AValue then
    Exit;

  FProjectName := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetThinkMode(AValue: TOllamaThinkMode);
begin
  if FThinkMode = AValue then
    Exit;

  FThinkMode := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetMaxSteps(AValue: integer);
begin
  if FMaxSteps = AValue then
    Exit;

  FMaxSteps := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetMaxPlanRequests(AValue: integer);
begin
  if FMaxPlanRequests = AValue then
    Exit;

  FMaxPlanRequests := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetRequestTimeout(AValue: integer);
begin
  if FRequestTimeout = AValue then
    Exit;

  FRequestTimeout := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetStreaming(AValue: boolean);
begin
  if FStreaming = AValue then
    Exit;

  FStreaming := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetKeepHistory(AValue: boolean);
begin
  if FKeepHistory = AValue then
    Exit;

  FKeepHistory := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetLog(AValue: boolean);
begin
  if FLog = AValue then
    Exit;

  FLog := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetLogToolResult(AValue: boolean);
begin
  if FLogToolResult = AValue then
    Exit;

  FLogToolResult := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetLoadAgentsMd(AValue: boolean);
begin
  if FLoadAgentsMd = AValue then
    Exit;

  FLoadAgentsMd := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetAgentsFileName(const AValue: string);
begin
  if FAgentsFileName = AValue then
    Exit;

  FAgentsFileName := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetAllowAccessToSystem(AValue: boolean);
begin
  if FAllowAccessToSystem = AValue then
    Exit;

  FAllowAccessToSystem := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetBlockSensitiveFiles(AValue: boolean);
begin
  if FBlockSensitiveFiles = AValue then
    Exit;

  FBlockSensitiveFiles := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetContextTotal(AValue: integer);
begin
  if FContextTotal = AValue then
    Exit;

  FContextTotal := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.SetEnabledTools(const AValue: TAgentFeatures);
begin
  if FEnabledTools = AValue then
    Exit;

  FEnabledTools := AValue;
  DoSettingsChanged;
end;

procedure TCustomOllamaAgent.OptionsChanged(Sender: TObject);
begin
  DoSettingsChanged;
end;

function TCustomOllamaAgent.ResolveExecShell(const AShell: string): string;
var
  SelectedShell: string;
begin
  SelectedShell := Trim(AShell);

  // Use the configured shell when the caller requests the native shell
  if (SelectedShell = string.Empty) or (LowerCase(SelectedShell) = 'native') then
    SelectedShell := Trim(FExecShellInfo);

  if (SelectedShell = string.Empty) or (LowerCase(SelectedShell) = 'native') then
  begin
    {$IFDEF WINDOWS}
    SelectedShell := 'cmd';
    {$ELSE}
    SelectedShell := 'bash';
    {$ENDIF}
  end;

  // Normalize executable paths and file extensions
  SelectedShell := LowerCase(ExtractFileName(SelectedShell));

  {$IFDEF WINDOWS}
  if (SelectedShell = 'cmd') or (SelectedShell = 'cmd.exe') then
    Result := 'cmd.exe'
  else if (SelectedShell = 'powershell') or (SelectedShell = 'powershell.exe') then
    Result := 'powershell.exe'
  else if (SelectedShell = 'pwsh') or (SelectedShell = 'pwsh.exe') then
    Result := 'pwsh.exe'
  else
    raise Exception.Create('Unsupported shell: ' + AShell);
  {$ELSE}
  if SelectedShell = 'sh' then
    Result := '/bin/sh'
  else if SelectedShell = 'bash' then
    Result := '/bin/bash'
  else if SelectedShell = 'zsh' then
    Result := '/bin/zsh'
  else if SelectedShell = 'fish' then
    Result := '/usr/bin/fish'
  else
    raise Exception.Create('Unsupported shell: ' + AShell);
  {$ENDIF}
end;

function TCustomOllamaAgent.RunExecCommand(const ACommand, AShell: string; ATimeoutMs: integer = -1): string;
var
  Call: TExecCommandCall;
  SelectedShell, HandlerResult, Output: string;
  ExitCode: integer;
  Allow: boolean;
begin
  Result := '{"error": "exec_command is disabled when system access is blocked"}';
  if not FAllowAccessToSystem then
    Exit;

  SelectedShell := ResolveExecShell(AShell);
  Allow := True;
  HandlerResult := string.Empty;

  // Give the host a chance to inspect or reject the command
  if Assigned(FOnExecCommand) then
  begin
    Call := TExecCommandCall.Create;
    try
      Call.Agent := Self;
      Call.Command := ACommand;
      Call.Shell := SelectedShell;
      Call.Allow := True;
      Call.Result := string.Empty;

      TThread.Synchronize(nil, @Call.Invoke);

      Allow := Call.Allow;
      HandlerResult := Call.Result;
    finally
      Call.Free;
    end;
  end;

  if not Allow then
  begin
    if HandlerResult <> string.Empty then
      Result := '{"error": ' + HandlerResult.ToJSON + '}'
    else
      Result := '{"error": "denied by host"}';
    Exit;
  end;

  LogLine(Format('ExecCommand shell="%s" command="%s"', [SelectedShell, Copy(ACommand, 1, 200)]), 'tool');

  ExitCode := -1;
  Output := ExecuteCommand(ACommand, SelectedShell, ExitCode, ATimeoutMs);

  // Treat an empty result with exit code 1 as a normal negative search result
  if (ExitCode = 1) and (Trim(Output) = string.Empty) then
  begin
    Result := rsCommandNoOutput;
    Exit;
  end;

  if ExitCode <> 0 then
  begin
    if Trim(Output) = string.Empty then
      Output := Format(rsCommandNoOutputExitCode, [ExitCode]);

    Result := Output + LineEnding + Format(rsCommandExitCode, [ExitCode]);
  end
  else
    Result := Output;
end;

function TCustomOllamaAgent.IsToolCancelled: boolean;
begin
  Result := FCancelled;
end;

function TCustomOllamaAgent.GetMode: TAgentMode;
begin
  if Assigned(FActiveChat) then
    Result := FActiveChat.Mode
  else
    Result := amTask;
end;

procedure TCustomOllamaAgent.SetMode(AValue: TAgentMode);
begin
  if Assigned(FActiveChat) then
    FActiveChat.Mode := AValue;
end;

function TCustomOllamaAgent.IsPlanStatus(const AStatus: string): boolean;
var
  Data: TJSONData;
begin
  Result := False;

  if not Assigned(FActiveChat) or FActiveChat.Plan.IsEmpty then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(FActiveChat.Plan.ToJSON);

      if Data is TJSONObject then
        Result := TJSONObject(Data).Get('status', string.Empty) = AStatus;
    except
      Result := False;
    end;
  finally
    Data.Free;
  end;
end;

function TCustomOllamaAgent.GetEffectiveFeatures: TAgentFeatures;
var
  PlanCompleted: boolean;
begin
  Result := FEnabledTools - FDisabledFeatures;

  // Talk mode allows only web and interactive tools
  if Mode = amTalk then
  begin
    Result := Result * [afWebTools, afInteractive];
    Exit;
  end;

  PlanCompleted := IsPlanStatus('completed');

  // Planning tools are always available during interviews
  if Mode = amInterview then
    Result := Result + [afPlanning];

  // Planning tools are available only in planning modes
  if not (Mode in [amPlan, amInterview]) then
    Result := Result - [afPlanning];

  // Finish is not allowed during planning
  if Mode = amPlan then
    Result := Result - [afFinish];

  if Mode = amInterview then
  begin
    if not Assigned(FActiveChat) or FActiveChat.Plan.IsEmpty then
    begin
      // Allow task tools when preparing interview questions, but do not ask questions yet
      Result := Result - [afInteractive, afFinish];
    end
    else if not PlanCompleted then
    begin
      // Planning and user interaction are available during the interview
      Result := Result - [afFileTools, afExecCommand, afGit, afFinish, afWebTools, afSkills];
    end
    else
    begin
      // Restore normal task tools after the interview
      Result := Result - [afPlanning];
    end;
  end;

  // User interaction is only allowed before the plan is submitted
  if (Mode = amPlan) and Assigned(FActiveChat) and not FActiveChat.Plan.IsEmpty then
    Result := Result - [afInteractive];
end;

function TCustomOllamaAgent.BuildDisabledToolsNames: string;
var
  Registry: TAgentToolRegistry;
  Names: TStringList;
  Tool: TAgentTool;
  EffectiveFeatures: TAgentFeatures;
  I: integer;
begin
  Names := TStringList.Create;
  Names.CaseSensitive := False;
  Names.Sorted := True;
  Names.Duplicates := dupIgnore;
  Registry := nil;

  try
    EffectiveFeatures := GetEffectiveFeatures;

    Registry := TAgentToolRegistry.Create(FEnabledTools, FAgentsFileName, FMaxToolOutputBytes, FSkillsOptions);

    // Include built-in tools disabled by their feature or individual setting
    for I := 0 to Registry.Count - 1 do
    begin
      Tool := Registry.Tools[I];

      if not (Tool.Feature in EffectiveFeatures) or ((FDisabledTools.IndexOf(Tool.Name) >= 0) and not
        ((Mode = amInterview) and (Tool.Feature = afPlanning))) then
        Names.Add(Tool.Name);
    end;

    // Disable input suggestions during interviews
    if Mode = amInterview then
      Names.Add('suggest_input');

    // Include individually disabled user-defined tools
    for I := 0 to FTools.Count - 1 do
      if (FDisabledTools.IndexOf(FTools[I].Name) >= 0) or ((Mode = amInterview) and not IsPlanStatus('completed')) then
        Names.Add(FTools[I].Name);

    Result := Names.CommaText;
  finally
    Registry.Free;
    Names.Free;
  end;
end;

function TCustomOllamaAgent.ResolveToolName(const AName: string): string;
var
  I: integer;
  Registry: TAgentToolRegistry;
begin
  Result := AName;

  // Preserve user-defined tools, which have priority over built-in aliases
  if FTools <> nil then
    for I := 0 to FTools.Count - 1 do
      if SameText(FTools[I].Name, AName) then
        Exit;

  Registry := TAgentToolRegistry.Create(FEnabledTools, FAgentsFileName, FMaxToolOutputBytes, FSkillsOptions);
  try
    Result := Registry.ResolveToolName(AName);
  finally
    Registry.Free;
  end;
end;

procedure TCustomOllamaAgent.DoLog(const AText: string);
var
  Call: TLogCall;
begin
  // Main thread logs synchronously so lines keep their order
  if GetCurrentThreadID = MainThreadID then
  begin
    if Assigned(FOnLog) then
    begin
      try
        FOnLog(Self, AText);
      except
        ; // Host handler raised, ignore to keep the agent consistent
      end;
    end
    else
    begin
      WriteLn(ErrOutput, AText);
      Flush(ErrOutput);
    end;
    Exit;
  end;
  Call := TLogCall.Create;
  Call.Agent := Self;
  Call.Text := AText;
  TThread.Queue(nil, @Call.Invoke);
end;

procedure TCustomOllamaAgent.LogLine(const AText: string; const ARole: string = 'agent');
var
  Prefix, DisplayText: string;
  TextLength: SizeInt;
begin
  if not FLog then
    Exit;

  Prefix := '[' + FormatDateTime('c', Now) + ']';

  TextLength := UTF8Length(AText);

  if Trim(ARole) <> string.Empty then
    Prefix := Prefix + ' [' + Trim(ARole) + '] [len=' + IntToStr(TextLength) + ']';

  DisplayText := AText;

  if TextLength > 1000 then
    DisplayText := UTF8Copy(AText, 1, 500) + LineEnding + '...' + LineEnding + UTF8Copy(AText, TextLength - 499, 500);

  DoLog(Prefix + ' ' + DisplayText);
end;

function TCustomOllamaAgent.ModelSupportsTools(out AErrorMsg: string): boolean;
var
  Kind: TOllamaErrorKind;
  ShowErr, Json: string;
  Data, Caps: TJSONData;
  Arr: TJSONArray;
  I, Idx: integer;
  HasTools: boolean;
  CapsStr: string;
begin
  Result := True;
  AErrorMsg := '';
  if not Assigned(FOllamaManager) then
    Exit;
  if Trim(FModelName) = '' then
    Exit;
  Idx := FCapabilitiesCache.IndexOfName(FModelName);
  if Idx >= 0 then
  begin
    Result := FCapabilitiesCache.ValueFromIndex[Idx] = '1';
    if not Result then
      AErrorMsg := Format(rsModelNoToolSupport, [FModelName]);
    Exit;
  end;
  Json := FOllamaManager.ShowModel(FModelName, Kind, ShowErr);
  if Kind <> oekNone then
  begin
    // Explicit 404 from /api/show means the model is not on the server
    if Kind = oekNotFound then
    begin
      Result := False;
      AErrorMsg := Format(rsModelUnavailable, [FModelName, FModelName]);
      Exit;
    end;
    // Transient errors (connection, timeout, server 5xx) leave Result = True
    Exit;
  end;
  Data := nil;
  try
    try
      Data := GetJSON(Json);
    except
      Data := nil;
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit;
    Caps := TJSONObject(Data).Find('capabilities');
    if (Caps = nil) or (Caps.JSONType <> jtArray) then
      Exit;
    Arr := TJSONArray(Caps);
    if Arr.Count = 0 then
      Exit;
    CapsStr := '';
    HasTools := False;
    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Strings[I] = 'tools' then
        HasTools := True;
      if CapsStr <> '' then
        CapsStr := CapsStr + ', ';
      CapsStr := CapsStr + Arr.Strings[I];
    end;
    if HasTools then
      FCapabilitiesCache.Values[FModelName] := '1'
    else
      FCapabilitiesCache.Values[FModelName] := '0';
    Result := HasTools;
    if not HasTools then
      AErrorMsg := Format(rsModelNoToolSupportCaps, [FModelName, CapsStr]);
  finally
    Data.Free;
  end;
end;

function TCustomOllamaAgent.SummarizeMessages(const AMessagesJson: string): string;
var
  Kind: TOllamaErrorKind;
  ErrMsg, SummJson: string;
  SummArr: TJSONArray;
  SysMsg, UserMsg: TJSONObject;
  SavedTimeout: integer;
begin
  Result := '';
  if not Assigned(FOllamaManager) then
    Exit;
  SummArr := TJSONArray.Create;
  try
    SysMsg := TJSONObject.Create;
    SysMsg.Add('role', 'system');
    SysMsg.Add('content', 'You are a conversation summarizer. Compress the provided ' +
      'conversation into a compact summary. Preserve: user goals, key facts, files ' +
      'modified, decisions made, remaining tasks. Drop: redundant tool output, ' +
      'greetings, intermediate reasoning. Write in the user''s language. Aim for 10-20% ' +
      'of the original length. Output only the summary.');
    SummArr.Add(SysMsg);
    UserMsg := TJSONObject.Create;
    UserMsg.Add('role', 'user');
    UserMsg.Add('content', 'Summarize this conversation:' + #10 + AMessagesJson);
    SummArr.Add(UserMsg);
    SummJson := SummArr.AsJSON;
  finally
    SummArr.Free;
  end;
  LogLine(Format('Summarizing conversation, input_len=%d', [Length(AMessagesJson)]));
  // Apply the agent-level timeout override during summarization
  SavedTimeout := FOllamaManager.RequestTimeout;
  if FRequestTimeout > 0 then
    FOllamaManager.RequestTimeout := FRequestTimeout;
  try
    Result := FOllamaManager.ChatWithTools(FModelName, SummJson, '', Kind, ErrMsg);
  finally
    FOllamaManager.RequestTimeout := SavedTimeout;
  end;
  if Kind <> oekNone then
  begin
    LogLine('Summarize failed: ' + ErrMsg);
    Result := '';
  end;
end;

function TCustomOllamaAgent.BuildToolsSchemaJson: string;
var
  Registry: TAgentToolRegistry;
  Features: TAgentFeatures;
begin
  Features := FEnabledTools;

  if Mode = amTalk then
    Features := Features * [afWebTools, afInteractive]
  else if not (Mode in [amPlan, amInterview]) then
    Features := Features - [afPlanning];

  Registry := TAgentToolRegistry.Create(Features, FAgentsFileName, FMaxToolOutputBytes, FSkillsOptions);
  try
    Result := Registry.BuildToolsSchemaJson(FTools);
  finally
    Registry.Free;
  end;
end;

function TCustomOllamaAgent.BuildToolsNames: string;
var
  Registry: TAgentToolRegistry;
  Features: TAgentFeatures;
begin
  Features := FEnabledTools;

  if Mode = amTalk then
    Features := Features * [afWebTools, afInteractive]
  else if not (Mode in [amPlan, amInterview]) then
    Features := Features - [afPlanning];

  Registry := TAgentToolRegistry.Create(Features, FAgentsFileName, FMaxToolOutputBytes, FSkillsOptions);
  try
    Result := Registry.BuildToolsNames(FTools);
  finally
    Registry.Free;
  end;
end;

function TCustomOllamaAgent.HandlePlanTool(AKind: TAgentToolKind; AArgs: TJSONObject): string;
var
  PlanData, ParsedPlanData, StepsData, SubstepsData: TJSONData;
  OldData, OldStepsData: TJSONData;
  PlanObj, OldPlanObj, StepObj: TJSONObject;
  NewPlan, NewStep: TJSONObject;
  Steps, OldSteps, NewSteps, Substeps: TJSONArray;
  IDs: TStringList;
  Goal, StepID, ValidationError: string;
  Operation, AfterID: string;
  CurrentIndex, CurrentSubstep, NextIndex, NextSubstep: integer;
  I, Index, TargetIndex: integer;
  ReopenedIndex: integer;
  TargetArray: TJSONArray;
  TargetObj: TJSONObject;
  WorkSteps: TJSONArray;
  IDsData: TJSONData;
  ParentStep: TJSONObject;
  CompletedPlan: boolean;

  function QuoteJson(const AValue: string): string;
  var
    JsonString: TJSONString;
  begin
    JsonString := TJSONString.Create(AValue);
    try
      Result := JsonString.AsJSON;
    finally
      JsonString.Free;
    end;
  end;

  function FindStep(AItems: TJSONArray; const AID: string): integer;
  var
    K: integer;
  begin
    Result := -1;

    if AItems = nil then
      Exit;

    for K := 0 to AItems.Count - 1 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(AItems.Items[K]).Get('id', string.Empty) = AID then
        Exit(K);
    end;
  end;

  function FindSubstep(AItems: TJSONArray; const AID: string): integer;
  var
    K: integer;
  begin
    Result := -1;

    if AItems = nil then
      Exit;

    for K := 0 to AItems.Count - 1 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(AItems.Items[K]).Get('id', string.Empty) = AID then
        Exit(K);
    end;
  end;

  function FindPlanItem(AItems: TJSONArray; const AID: string; out AParent: TJSONArray; out AIndex: integer): TJSONObject;
  var
    K: integer;
    Item: TJSONObject;
    ChildrenData: TJSONData;
  begin
    Result := nil;
    AParent := nil;
    AIndex := -1;

    if AItems = nil then
      Exit;

    for K := 0 to AItems.Count - 1 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      Item := TJSONObject(AItems.Items[K]);

      if Item.Get('id', string.Empty) = AID then
      begin
        Result := Item;
        AParent := AItems;
        AIndex := K;
        Exit;
      end;

      ChildrenData := Item.Find('substeps');

      if ChildrenData is TJSONArray then
      begin
        Result := FindPlanItem(TJSONArray(ChildrenData), AID, AParent, AIndex);

        if Result <> nil then
          Exit;
      end;
    end;
  end;

  function HasActiveStep(AStep: TJSONObject): boolean;
  var
    ChildrenData: TJSONData;
    Children: TJSONArray;
    K: integer;
  begin
    Result := False;

    if AStep = nil then
      Exit;

    if AStep.Get('status', string.Empty) = 'in_progress' then
      Exit(True);

    ChildrenData := AStep.Find('substeps');

    if not (ChildrenData is TJSONArray) then
      Exit;

    Children := TJSONArray(ChildrenData);

    for K := 0 to Children.Count - 1 do
    begin
      if Children.Items[K].JSONType <> jtObject then
        Continue;

      if HasActiveStep(TJSONObject(Children.Items[K])) then
        Exit(True);
    end;
  end;

  function HasCompletedStep(AStep: TJSONObject): boolean;
  var
    ChildrenData: TJSONData;
    Children: TJSONArray;
    K: integer;
  begin
    Result := False;

    if AStep = nil then
      Exit;

    if AStep.Get('status', string.Empty) = 'completed' then
      Exit(True);

    ChildrenData := AStep.Find('substeps');

    if not (ChildrenData is TJSONArray) then
      Exit;

    Children := TJSONArray(ChildrenData);

    for K := 0 to Children.Count - 1 do
    begin
      if Children.Items[K].JSONType <> jtObject then
        Continue;

      if HasCompletedStep(TJSONObject(Children.Items[K])) then
        Exit(True);
    end;
  end;

  function RemovePlanItem(AItems: TJSONArray; const AID: string): boolean;
  var
    K: integer;
    Item: TJSONObject;
    ChildrenData: TJSONData;
  begin
    Result := False;

    if AItems = nil then
      Exit;

    for K := AItems.Count - 1 downto 0 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      Item := TJSONObject(AItems.Items[K]);

      if Item.Get('id', string.Empty) = AID then
      begin
        if Item.Get('status', string.Empty) = 'in_progress' then
          Exit;

        AItems.Delete(K);
        Exit(True);
      end;

      ChildrenData := Item.Find('substeps');

      if ChildrenData is TJSONArray then
      begin
        if RemovePlanItem(TJSONArray(ChildrenData), AID) then
          Exit(True);
      end;
    end;
  end;

  function GetCurrentStep(AItems: TJSONArray): integer;
  var
    K: integer;
  begin
    Result := -1;

    if AItems = nil then
      Exit;

    for K := 0 to AItems.Count - 1 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(AItems.Items[K]).Get('status', string.Empty) = 'in_progress' then
        Exit(K);
    end;
  end;

  function GetCurrentSubstep(AItems: TJSONArray): integer;
  var
    K: integer;
  begin
    Result := -1;

    if AItems = nil then
      Exit;

    for K := 0 to AItems.Count - 1 do
    begin
      if AItems.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(AItems.Items[K]).Get('status', string.Empty) = 'in_progress' then
        Exit(K);
    end;
  end;

  function ValidateStep(AStep: TJSONObject; AAllowSubsteps: boolean): boolean;
  var
    ID: string;
    ChildrenData: TJSONData;
    Children: TJSONArray;
    Child: TJSONObject;
    K: integer;
  begin
    Result := False;

    if AStep = nil then
    begin
      ValidationError := 'every plan step must be an object';
      Exit;
    end;

    ID := Trim(AStep.Get('id', string.Empty));

    if (ID = string.Empty) then
    begin
      ValidationError := 'every step requires id';
      Exit;
    end;

    // Root steps may omit a title and description
    if (not AAllowSubsteps) and (Trim(AStep.Get('title', string.Empty)) = string.Empty) and
      (Trim(AStep.Get('description', string.Empty)) = string.Empty) then
    begin
      ValidationError := 'every substep requires title or description';
      Exit;
    end;

    if IDs.IndexOf(ID) >= 0 then
    begin
      ValidationError := 'plan step IDs must be unique';
      Exit;
    end;

    IDs.Add(ID);

    ChildrenData := AStep.Find('substeps');

    if ChildrenData = nil then
    begin
      Result := True;
      Exit;
    end;

    if not AAllowSubsteps then
    begin
      ValidationError := 'nested substeps are not supported';
      Exit;
    end;

    if not (ChildrenData is TJSONArray) then
    begin
      ValidationError := 'substeps must be an array';
      Exit;
    end;

    Children := TJSONArray(ChildrenData);

    // An empty substeps array represents an executable step
    if Children.Count = 0 then
    begin
      Result := True;
      Exit;
    end;

    if Children.Count > 100 then
    begin
      ValidationError := 'a step cannot contain more than 100 substeps';
      Exit;
    end;

    for K := 0 to Children.Count - 1 do
    begin
      if Children.Items[K].JSONType <> jtObject then
      begin
        ValidationError := 'every substep must be an object';
        Exit;
      end;

      Child := TJSONObject(Children.Items[K]);

      if not ValidateStep(Child, False) then
        Exit;
    end;

    Result := True;
  end;

  function NormalizeStep(ASource: TJSONObject; const AStatus: string): TJSONObject;
  var
    Item, ChildItem: TJSONObject;
    ChildrenData: TJSONData;
    Children, NormalizedChildren: TJSONArray;
    K: integer;
  begin
    Item := TJSONObject(ASource.Clone);

    Item.Delete('status');
    Item.Delete('result');
    Item.Delete('substeps');

    if Trim(Item.Get('title', string.Empty)) = string.Empty then
    begin
      if Item.Find('title') <> nil then
        Item.Strings['title'] := Item.Get('description', string.Empty)
      else
        Item.Add('title', Item.Get('description', string.Empty));
    end;

    if Trim(Item.Get('description', string.Empty)) = string.Empty then
    begin
      if Item.Find('description') <> nil then
        Item.Strings['description'] := Item.Get('title', string.Empty)
      else
        Item.Add('description', Item.Get('title', string.Empty));
    end;

    Item.Add('status', AStatus);
    Item.Add('result', string.Empty);

    ChildrenData := ASource.Find('substeps');

    if ChildrenData is TJSONArray then
    begin
      Children := TJSONArray(ChildrenData);

      // Store substeps only for actual parent steps
      if Children.Count > 0 then
      begin
        NormalizedChildren := TJSONArray.Create;

        for K := 0 to Children.Count - 1 do
        begin
          ChildItem := NormalizeStep(TJSONObject(Children.Items[K]), 'pending');
          NormalizedChildren.Add(ChildItem);
        end;

        Item.Add('substeps', NormalizedChildren);
      end;
    end;

    Result := Item;
  end;

  function MergePlanSteps(ASource, AOld: TJSONArray): TJSONArray;
  var
    SourceItem, OldItem, Item: TJSONObject;
    SourceChildrenData, OldChildrenData: TJSONData;
    SourceChildren, OldChildren, MergedChildren: TJSONArray;
    OldIndex, K: integer;
    StepStatus: string;

    function HasPendingStep(AItems: TJSONArray): boolean;
    var
      J: integer;
    begin
      Result := False;

      if AItems = nil then
        Exit;

      for J := 0 to AItems.Count - 1 do
      begin
        if AItems.Items[J].JSONType <> jtObject then
          Continue;

        if TJSONObject(AItems.Items[J]).Get('status', 'pending') = 'pending' then
          Exit(True);
      end;
    end;

  begin
    Result := nil;

    if ASource = nil then
    begin
      if AOld <> nil then
      begin
        Result := TJSONArray.Create;

        for K := 0 to AOld.Count - 1 do
        begin
          if AOld.Items[K].JSONType <> jtObject then
            Continue;

          OldItem := TJSONObject(AOld.Items[K]);

          if OldItem.Get('status', 'pending') = 'completed' then
            Result.Add(OldItem.Clone);
        end;

        if Result.Count = 0 then
        begin
          Result.Free;
          Result := nil;
        end;
      end;

      Exit;
    end;

    Result := TJSONArray.Create;

    for K := 0 to ASource.Count - 1 do
    begin
      SourceItem := TJSONObject(ASource.Items[K]);
      OldIndex := FindStep(AOld, SourceItem.Get('id', string.Empty));

      if OldIndex < 0 then
      begin
        Result.Add(NormalizeStep(SourceItem, 'pending'));
        Continue;
      end;

      OldItem := TJSONObject(AOld.Items[OldIndex]);
      StepStatus := OldItem.Get('status', 'pending');

      if StepStatus = 'completed' then
      begin
        Result.Add(OldItem.Clone);
        Continue;
      end;

      Item := TJSONObject(SourceItem.Clone);
      Item.Delete('status');
      Item.Delete('result');
      Item.Delete('substeps');

      Item.Add('status', StepStatus);
      Item.Add('result', OldItem.Get('result', string.Empty));

      SourceChildrenData := SourceItem.Find('substeps');
      OldChildrenData := OldItem.Find('substeps');

      SourceChildren := nil;
      OldChildren := nil;

      if SourceChildrenData is TJSONArray then
        SourceChildren := TJSONArray(SourceChildrenData);

      if OldChildrenData is TJSONArray then
        OldChildren := TJSONArray(OldChildrenData);

      // Preserve existing nested tasks when the replacement omits substeps
      if (SourceChildrenData = nil) and (OldChildren <> nil) then
        MergedChildren := TJSONArray(OldChildren.Clone)
      else
        MergedChildren := MergePlanSteps(SourceChildren, OldChildren);

      if ValidationError <> string.Empty then
      begin
        Item.Free;
        Result.Free;
        Result := nil;
        Exit;
      end;

      if MergedChildren <> nil then
      begin
        Item.Add('substeps', MergedChildren);

        // Reopen a completed parent when new pending substeps were added
        if (StepStatus = 'completed') and HasPendingStep(MergedChildren) then
        begin
          Item.Strings['status'] := 'pending';
          Item.Strings['result'] := string.Empty;

          if (AOld = OldSteps) and (ReopenedIndex < 0) then
            ReopenedIndex := K;
        end;
      end
      else if StepStatus = 'completed' then
      begin
        // Keep completed steps without substeps exactly as they were stored
        Item.Free;
        Result.Add(OldItem.Clone);
        Continue;
      end;

      Result.Add(Item);
    end;

    // Automatically preserve completed steps omitted from the replacement
    if AOld <> nil then
      for K := 0 to AOld.Count - 1 do
      begin
        if AOld.Items[K].JSONType <> jtObject then
          Continue;

        OldItem := TJSONObject(AOld.Items[K]);

        if (OldItem.Get('status', 'pending') = 'completed') and (FindStep(ASource, OldItem.Get('id', string.Empty)) < 0) then
          Result.Add(OldItem.Clone);
      end;
  end;

  procedure ActivateStep(ASteps: TJSONArray; AIndex: integer);
  var
    Item: TJSONObject;
    ChildrenData: TJSONData;
    Children: TJSONArray;
    K: integer;
  begin
    if (AIndex < 0) or (AIndex >= ASteps.Count) then
      Exit;

    Item := TJSONObject(ASteps.Items[AIndex]);
    Item.Strings['status'] := 'in_progress';

    ChildrenData := Item.Find('substeps');

    if not (ChildrenData is TJSONArray) then
      Exit;

    Children := TJSONArray(ChildrenData);

    for K := 0 to Children.Count - 1 do
    begin
      if Children.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(Children.Items[K]).Get('status', string.Empty) = 'pending' then
      begin
        TJSONObject(Children.Items[K]).Strings['status'] := 'in_progress';
        Break;
      end;
    end;
  end;

  procedure ActivateNextStep(ASteps: TJSONArray; out AIndex: integer);
  var
    K: integer;
  begin
    AIndex := -1;

    for K := 0 to ASteps.Count - 1 do
    begin
      if ASteps.Items[K].JSONType <> jtObject then
        Continue;

      if TJSONObject(ASteps.Items[K]).Get('status', string.Empty) = 'pending' then
      begin
        AIndex := K;
        ActivateStep(ASteps, K);
        Exit;
      end;
    end;
  end;

begin
  Result := '{"error":"invalid plan operation"}';

  if AArgs = nil then
    Exit('{"error":"arguments are required"}');

  if not (Mode in [amPlan, amInterview]) then
    Exit('{"error":"plan tools are available only in planning modes"}');

  if not Assigned(FActiveChat) then
    Exit('{"error":"active chat is not assigned"}');

  OldData := nil;
  ParsedPlanData := nil;
  NewPlan := nil;
  NewSteps := nil;

  WorkSteps := nil;

  IDs := TStringList.Create;
  IDs.CaseSensitive := True;
  IDs.Sorted := False;

  try
    try
      case AKind of
        atkSubmitPlan, atkUpdatePlan:
        begin
          Operation := string.Empty;
          AfterID := string.Empty;
          WorkSteps := nil;

          if AKind = atkUpdatePlan then
          begin
            Operation := LowerCase(Trim(AArgs.Get('operation', string.Empty)));

            if (Operation <> 'insert') and (Operation <> 'remove') and (Operation <> 'update') then
              Exit('{"error":"unsupported or missing update_plan operation. Supported operations: insert, remove, update. Use submit_plan to create a new plan after completion."}');
          end;

          OldPlanObj := nil;
          OldSteps := nil;
          CompletedPlan := False;

          if not FActiveChat.Plan.IsEmpty then
          begin
            OldData := GetJSON(FActiveChat.Plan.ToJSON);

            if OldData.JSONType = jtObject then
            begin
              OldPlanObj := TJSONObject(OldData);
              OldStepsData := OldPlanObj.Find('steps');

              if OldStepsData is TJSONArray then
                OldSteps := TJSONArray(OldStepsData);

              CompletedPlan := OldPlanObj.Get('status', string.Empty) = 'completed';
            end;
          end;

          if AKind = atkSubmitPlan then
          begin
            if not FActiveChat.Plan.IsEmpty and not CompletedPlan then
              Exit('{"error":"a plan already exists; use update_plan instead"}');
          end
          else if FActiveChat.Plan.IsEmpty or (OldSteps = nil) then
            Exit('{"error":"there is no existing plan to update"}');

          if (Operation = 'insert') or (Operation = 'remove') or (Operation = 'update') then
          begin
            Goal := OldPlanObj.Get('goal', string.Empty);
            WorkSteps := TJSONArray(OldSteps.Clone);
            Steps := WorkSteps;

            if Operation = 'insert' then
            begin
              StepsData := AArgs.Find('steps');

              if not (StepsData is TJSONArray) then
                Exit('{"error":"steps must be an array"}');

              if TJSONArray(StepsData).Count = 0 then
                Exit('{"error":"at least one step is required"}');

              AfterID := Trim(AArgs.Get('after_id', string.Empty));

              TargetArray := Steps;
              TargetIndex := -1;
              ParentStep := nil;

              if AfterID <> string.Empty then
              begin
                TargetObj := FindPlanItem(Steps, AfterID, TargetArray, TargetIndex);

                if TargetObj = nil then
                  Exit('{"error":"after_id was not found in the plan"}');

                // Find the parent step when inserting after a substep
                if TargetArray <> Steps then
                begin
                  for Index := 0 to Steps.Count - 1 do
                  begin
                    if Steps.Items[Index].JSONType <> jtObject then
                      Continue;

                    ParentStep := TJSONObject(Steps.Items[Index]);

                    SubstepsData := ParentStep.Find('substeps');

                    if SubstepsData = TargetArray then
                      Break;

                    ParentStep := nil;
                  end;
                end;
              end;

              for I := 0 to TJSONArray(StepsData).Count - 1 do
              begin
                if TJSONArray(StepsData).Items[I].JSONType <> jtObject then
                  Exit('{"error":"every inserted step must be an object"}');

                NewStep := NormalizeStep(TJSONObject(TJSONArray(StepsData).Items[I]), 'pending');

                if AfterID = string.Empty then
                  Steps.Insert(I, NewStep)
                else
                begin
                  Inc(TargetIndex);
                  TargetArray.Insert(TargetIndex, NewStep);
                end;
              end;

              if (ParentStep <> nil) and (ParentStep.Get('status', string.Empty) = 'completed') then
                Exit('{"error":"cannot insert substeps into a completed parent step"}');
            end
            else if Operation = 'remove' then
            begin
              // Accept multiple parameter formats for step IDs
              IDs.Clear;
              IDsData := AArgs.Find('ids');

              if IDsData = nil then
                IDsData := AArgs.Find('steps');

              if IDsData is TJSONArray then
              begin
                if TJSONArray(IDsData).Count = 0 then
                  Exit('{"error":"at least one step ID is required"}');

                for I := 0 to TJSONArray(IDsData).Count - 1 do
                begin
                  if TJSONArray(IDsData).Items[I].JSONType = jtString then
                    StepID := Trim(TJSONArray(IDsData).Strings[I])
                  else if TJSONArray(IDsData).Items[I].JSONType = jtObject then
                    StepID := Trim(TJSONObject(TJSONArray(IDsData).Items[I]).Get('id', string.Empty))
                  else
                    Exit('{"error":"each step ID must be a string or an object containing id"}');

                  if StepID = string.Empty then
                    Exit('{"error":"step ID cannot be empty"}');

                  if IDs.IndexOf(StepID) >= 0 then
                    Exit('{"error":' + QuoteJson('duplicate step ID: ' + StepID) + '}');

                  IDs.Add(StepID);
                end;
              end
              else if IDsData is TJSONString then
              begin
                StepID := Trim(TJSONString(IDsData).AsString);

                if StepID = string.Empty then
                  Exit('{"error":"step ID cannot be empty"}');

                IDs.Add(StepID);
              end
              else if AArgs.Find('step_id') is TJSONString then
              begin
                StepID := Trim(AArgs.Get('step_id', string.Empty));

                if StepID = string.Empty then
                  Exit('{"error":"step ID cannot be empty"}');

                IDs.Add(StepID);
              end
              else
                Exit('{"error":"provide ids, steps or step_id to identify steps for removal"}');

              for I := 0 to IDs.Count - 1 do
              begin
                StepID := IDs[I];

                TargetObj := FindPlanItem(Steps, StepID, TargetArray, TargetIndex);

                if TargetObj = nil then
                  Exit('{"error":' + QuoteJson('step ID not found: ' + StepID) + '}');

                if HasCompletedStep(TargetObj) then
                  Exit('{"error":"completed steps and their parents cannot be removed"}');

                if HasActiveStep(TargetObj) then
                  Exit('{"error":"active steps and their parents cannot be removed"}');

                TargetArray.Delete(TargetIndex);
              end;
            end
            else if Operation = 'update' then
            begin
              StepsData := AArgs.Find('steps');

              if not (StepsData is TJSONArray) then
                Exit('{"error":"steps must be an array"}');

              if TJSONArray(StepsData).Count = 0 then
                Exit('{"error":"at least one step is required"}');

              for I := 0 to TJSONArray(StepsData).Count - 1 do
              begin
                if TJSONArray(StepsData).Items[I].JSONType <> jtObject then
                  Exit('{"error":"every updated step must be an object"}');

                StepObj := TJSONObject(TJSONArray(StepsData).Items[I]);
                StepID := Trim(StepObj.Get('id', string.Empty));

                if StepID = string.Empty then
                  Exit('{"error":"every updated step requires id"}');

                TargetObj := FindPlanItem(Steps, StepID, TargetArray, TargetIndex);

                if TargetObj = nil then
                  Exit('{"error":' + QuoteJson('step ID not found: ' + StepID) + '}');

                if TargetObj.Get('status', 'pending') = 'completed' then
                  Exit('{"error":"completed steps cannot be modified"}');

                if (Trim(StepObj.Get('title', string.Empty)) = string.Empty) and
                  (Trim(StepObj.Get('description', string.Empty)) = string.Empty) then
                  Exit('{"error":"updated step requires title or description"}');

                if StepObj.Find('title') <> nil then
                  TargetObj.Strings['title'] := StepObj.Get('title', string.Empty);

                if StepObj.Find('description') <> nil then
                  TargetObj.Strings['description'] := StepObj.Get('description', string.Empty);

                if (Trim(TargetObj.Get('title', string.Empty)) = string.Empty) and
                  (Trim(TargetObj.Get('description', string.Empty)) = string.Empty) then
                  Exit('{"error":"updated step must have a non-empty title or description"}');
              end;
            end;
          end
          else
          begin
            PlanData := AArgs.Find('plan');
            PlanObj := nil;

            if PlanData is TJSONObject then
              PlanObj := TJSONObject(PlanData)
            else if PlanData is TJSONString then
            begin
              if Trim(TJSONString(PlanData).AsString) = string.Empty then
                Exit('{"error":"plan string cannot be empty"}');

              try
                ParsedPlanData := GetJSON(TJSONString(PlanData).AsString);
              except
                Exit('{"error":"plan string contains invalid JSON"}');
              end;

              if not (ParsedPlanData is TJSONObject) then
                Exit('{"error":"plan string must contain a JSON object"}');
              PlanObj := TJSONObject(ParsedPlanData);
            end
            else
              Exit('{"error":"plan must be a JSON object or JSON string"}');

            Goal := Trim(PlanObj.Get('goal', string.Empty));
            StepsData := PlanObj.Find('steps');

            if not (StepsData is TJSONArray) then
              Exit('{"error":"plan steps must be an array"}');

            Steps := TJSONArray(StepsData);
          end;

          if (Steps.Count = 0) or (Steps.Count > 100) then
            Exit('{"error":"plan must contain between 1 and 100 steps"}');

          // Validate all steps and substeps before modifying the stored plan
          IDs.Clear;
          ValidationError := string.Empty;

          for I := 0 to Steps.Count - 1 do
          begin
            if Steps.Items[I].JSONType <> jtObject then
              Exit('{"error":"every plan step must be an object"}');

            if not ValidateStep(TJSONObject(Steps.Items[I]), True) then
              Exit('{"error":' + QuoteJson(ValidationError) + '}');
          end;

          // Preserve the existing plan structure for explicit operations
          ReopenedIndex := -1;

          NewPlan := TJSONObject.Create;
          NewPlan.Add('goal', Goal);
          NewPlan.Add('status', 'executing');

          if AKind = atkSubmitPlan then
          begin
            NewSteps := TJSONArray.Create;

            for I := 0 to Steps.Count - 1 do
              NewSteps.Add(NormalizeStep(TJSONObject(Steps.Items[I]), 'pending'));
          end
          else if Operation = 'insert' then
          begin
            NewSteps := TJSONArray(Steps.Clone);
          end
          else if Operation = 'remove' then
          begin
            NewSteps := TJSONArray(Steps.Clone);
          end
          else if Operation = 'update' then
          begin
            NewSteps := TJSONArray(Steps.Clone);
          end
          else
            Exit('{"error":"unsupported update_plan operation"}');

          CurrentIndex := GetCurrentStep(NewSteps);

          if (CurrentIndex < -1) or (CurrentIndex >= NewSteps.Count) then
            Exit('{"error":"invalid current step index after plan update"}');

          if ReopenedIndex >= 0 then
          begin
            // Return the previously active step and substep to pending
            if CurrentIndex >= 0 then
            begin
              StepObj := TJSONObject(NewSteps.Items[CurrentIndex]);
              StepObj.Strings['status'] := 'pending';

              SubstepsData := StepObj.Find('substeps');

              if SubstepsData is TJSONArray then
              begin
                Substeps := TJSONArray(SubstepsData);

                for I := 0 to Substeps.Count - 1 do
                begin
                  if Substeps.Items[I].JSONType <> jtObject then
                    Continue;

                  if TJSONObject(Substeps.Items[I]).Get('status', string.Empty) = 'in_progress' then
                    TJSONObject(Substeps.Items[I]).Strings['status'] := 'pending';
                end;
              end;
            end;

            // Resume execution from the reopened parent step
            ActivateStep(NewSteps, ReopenedIndex);
            CurrentIndex := ReopenedIndex;
          end
          else if AKind = atkSubmitPlan then
          begin
            CurrentIndex := 0;
            ActivateStep(NewSteps, CurrentIndex);
          end
          else if CurrentIndex < 0 then
            ActivateNextStep(NewSteps, CurrentIndex);

          CurrentSubstep := -1;

          if CurrentIndex >= 0 then
          begin
            SubstepsData := TJSONObject(NewSteps.Items[CurrentIndex]).Find('substeps');

            if SubstepsData is TJSONArray then
              CurrentSubstep := GetCurrentSubstep(TJSONArray(SubstepsData));
          end
          else
            NewPlan.Strings['status'] := 'completed';

          NewPlan.Add('current_step', CurrentIndex);
          NewPlan.Add('current_substep', CurrentSubstep);
          NewPlan.Add('steps', NewSteps);
          NewSteps := nil;

          if not FActiveChat.Plan.LoadFromJSON(NewPlan.AsJSON) then
            Exit('{"error":"failed to save the plan"}');

          Result := '{"ok":true,"status":' + QuoteJson(NewPlan.Get('status', 'executing')) + ',"steps":' +
            IntToStr(Steps.Count) + '}';
        end;

        atkCompleteStep:
        begin
          if FActiveChat.Plan.IsEmpty then
            Exit('{"error":"there is no active plan"}');

          StepID := Trim(AArgs.Get('step_id', string.Empty));
          Goal := Trim(AArgs.Get('result', string.Empty));

          if (StepID = string.Empty) or (Goal = string.Empty) then
            Exit('{"error":"step_id and result are required"}');

          OldData := GetJSON(FActiveChat.Plan.ToJSON);

          if OldData.JSONType <> jtObject then
            Exit('{"error":"stored plan is invalid"}');

          OldPlanObj := TJSONObject(OldData);
          OldStepsData := OldPlanObj.Find('steps');

          if not (OldStepsData is TJSONArray) then
            Exit('{"error":"stored plan steps are invalid"}');

          OldSteps := TJSONArray(OldStepsData);
          CurrentIndex := GetCurrentStep(OldSteps);

          if CurrentIndex < 0 then
            Exit('{"error":"there is no current step"}');

          StepObj := TJSONObject(OldSteps.Items[CurrentIndex]);
          SubstepsData := StepObj.Find('substeps');

          if (SubstepsData is TJSONArray) and (TJSONArray(SubstepsData).Count > 0) then
          begin
            Substeps := TJSONArray(SubstepsData);
            CurrentSubstep := GetCurrentSubstep(Substeps);

            if CurrentSubstep < 0 then
              Exit('{"error":"there is no current substep"}');

            NewStep := TJSONObject(Substeps.Items[CurrentSubstep]);

            if NewStep.Get('id', string.Empty) <> StepID then
              Exit('{"error":"only the current substep can be completed"}');

            NewStep.Strings['status'] := 'completed';
            NewStep.Strings['result'] := Goal;

            // Activate the next pending substep
            NextSubstep := -1;

            for I := 0 to Substeps.Count - 1 do
            begin
              if Substeps.Items[I].JSONType <> jtObject then
                Continue;

              if TJSONObject(Substeps.Items[I]).Get('status', string.Empty) = 'pending' then
              begin
                NextSubstep := I;
                Break;
              end;
            end;

            if NextSubstep >= 0 then
              TJSONObject(Substeps.Items[NextSubstep]).Strings['status'] := 'in_progress'
            else
            begin
              StepObj.Strings['status'] := 'completed';
              StepObj.Strings['result'] := 'All substeps completed.';
            end;
          end
          else
          begin
            if StepObj.Get('id', string.Empty) <> StepID then
              Exit('{"error":"only the current step can be completed"}');

            StepObj.Strings['status'] := 'completed';
            StepObj.Strings['result'] := Goal;
          end;

          // Activate the next top-level step when the current one is complete
          if StepObj.Get('status', string.Empty) = 'completed' then
            ActivateNextStep(OldSteps, NextIndex)
          else
            NextIndex := CurrentIndex;

          if NextIndex >= 0 then
          begin
            OldPlanObj.Strings['status'] := 'executing';
            CurrentSubstep := -1;

            SubstepsData := TJSONObject(OldSteps.Items[NextIndex]).Find('substeps');

            if SubstepsData is TJSONArray then
              CurrentSubstep := GetCurrentSubstep(TJSONArray(SubstepsData));
          end
          else
          begin
            OldPlanObj.Strings['status'] := 'completed';
            CurrentSubstep := -1;
          end;

          OldPlanObj.Integers['current_step'] := NextIndex;
          OldPlanObj.Integers['current_substep'] := CurrentSubstep;

          if not FActiveChat.Plan.LoadFromJSON(OldPlanObj.AsJSON) then
            Exit('{"error":"failed to save the updated plan"}');

          if NextIndex >= 0 then
          begin
            if CurrentSubstep >= 0 then
              Result := '{"ok":true,"completed_step":' + QuoteJson(StepID) + ',"next_step":' +
                QuoteJson(TJSONObject(TJSONArray(TJSONObject(OldSteps.Items[NextIndex]).Find('substeps'))
                .Items[CurrentSubstep]).Get('id', string.Empty)) + '}'
            else
              Result := '{"ok":true,"completed_step":' + QuoteJson(StepID) + ',"next_step":' +
                QuoteJson(TJSONObject(OldSteps.Items[NextIndex]).Get('id', string.Empty)) + '}';
          end
          else
          begin
            FActiveChat.Plan.MarkFinalizationPending;
            Result := '{"ok":true,"completed_step":' + QuoteJson(StepID) + ',"status":"completed"}';
          end;
        end;

        else
          Result := '{"error":"unsupported plan operation"}';
      end;
    except
      on E: Exception do
        Result := '{"error":' + QuoteJson(E.Message) + '}';
    end;
  finally
    NewSteps.Free;
    NewPlan.Free;
    WorkSteps.Free;
    ParsedPlanData.Free;
    OldData.Free;
    IDs.Free;
  end;
end;

function TCustomOllamaAgent.DispatchTool(const AName, AArgsJson: string): string;
var
  Preview: string;
begin
  Result := DispatchToolWithPreview(AName, AArgsJson, Preview);
end;

function TCustomOllamaAgent.DispatchToolWithPreview(const AName, AArgsJson: string; out APreview: string): string;
var
  ToolRuntime: TAgentToolRuntime;
begin
  APreview := string.Empty;

  if (Mode = amInterview) and SameText(AName, 'suggest_input') then
    Exit('{"error": "suggest_input is disabled during interviews"}');

  // Log the exact plan JSON received from the model
  if SameText(AName, 'submit_plan') or SameText(AName, 'update_plan') then
    LogLine(AName + ' arguments JSON: ' + AArgsJson, 'tool');

  ToolRuntime := TAgentToolRuntime.Create;
  try
    ToolRuntime.Configure(
      GetEffectiveRootPath,
      FToolPathAliases,
      FAllowAccessToSystem,
      FBlockSensitiveFiles,
      FLoadAgentsMd,
      FAgentsFileName,
      FSkillsManager.Path,
      FMaxToolOutputBytes, FPreviewLimit, @LogLine, @RunExecCommand, FOnAskUser,
      FOnSuggestInput, @IsToolCancelled,
      FWebOptions,
      FSkillsOptions,
      Self, @HandlePlanTool
      );

    // Disabled features and tools are advisory restrictions for the model only
    try
      Result := FToolExecutor.Execute(Self, FEnabledTools, GetEffectiveFeatures, FDisabledTools, FAgentsFileName,
        FTools, ToolRuntime, AName, AArgsJson, @BuildUnknownToolError);
    except
      on E: Exception do
        Result := '{"error": ' + E.Message.ToJSON + '}';
    end;

    // Build a display preview without changing the result returned to the model
    ToolRuntime.SetErrorPreview(AName, Result);
    APreview := ToolRuntime.Preview;
  finally
    ToolRuntime.Free;
  end;
end;

function TCustomOllamaAgent.BuildUnknownToolError(const AName: string): string;
var
  Available, Hint, BestName: string;
  LowName: string;
  Names: TStringList;
  I, Dist, BestDist: integer;

// Returns a replacement hint for known aliases from other agent frameworks
  function SuggestFor(const AName: string): string;
  begin
    if (AName = 'glob') or (AName = 'search_files') or (AName = 'find') or (AName = 'find_files') then
      Exit('use glob with a pattern like "*.pas" or "src/*.md"');
    if (AName = 'bash') or (AName = 'shell') or (AName = 'run') or (AName = 'execute') then
      Exit('use exec_command');
    if (AName = 'read') or (AName = 'view') or (AName = 'open') then
      Exit('use open_file');
    if (AName = 'write') or (AName = 'create') or (AName = 'save') then
      Exit('use write_file');
    if (AName = 'edit') or (AName = 'replace') then
      Exit('use edit_file');
    if (AName = 'delete') or (AName = 'remove') or (AName = 'rm') then
      Exit('use delete_file');
    if (AName = 'ls') or (AName = 'dir') then
      Exit('use list_files');
    if (AName = 'search') or (AName = 'rg') or (AName = 'ripgrep') then
      Exit('use grep');
    Result := '';
  end;

begin
  Available := BuildToolsNames;
  if Available = '' then
    Available := 'none';
  LowName := LowerCase(AName);
  Hint := SuggestFor(LowName);
  BestName := '';

  // Fall back to fuzzy matching against the actual tool list
  if (Hint = '') and (Available <> 'none') then
  begin
    Names := TStringList.Create;
    try
      Names.CommaText := Available;
      // First check for hallucinated suffixes, such as open_file_xxx
      for I := 0 to Names.Count - 1 do
      begin
        if (Length(Names[I]) >= 4) and (Length(LowName) > Length(Names[I])) and
          (Copy(LowName, 1, Length(Names[I])) = LowerCase(Names[I])) then
        begin
          BestName := Names[I];
          Break;
        end;
      end;
      // Then fall back to small edit distance for typos
      if BestName = '' then
      begin
        BestDist := MaxInt;
        for I := 0 to Names.Count - 1 do
        begin
          Dist := LevenshteinDistance(LowName, LowerCase(Names[I]));
          if Dist < BestDist then
          begin
            BestDist := Dist;
            BestName := Names[I];
          end;
        end;
        if BestDist > 3 then
          BestName := '';
      end;
    finally
      Names.Free;
    end;
    if BestName <> '' then
      Hint := 'the tool is named "' + BestName + '", not "' + AName + '". ' +
        'Tool names must match exactly, do not append suffixes or variations. ' + 'Retry with name="' + BestName + '".';
  end;

  Result := '{"error": "unknown tool: ' + AName + '", ';
  if Hint <> '' then
    Result := Result + '"hint": ' + Hint.ToJSON + ', ';
  Result := Result + '"available_tools": ' + Available.ToJSON + '}';
end;

{%EndRegion}

end.
