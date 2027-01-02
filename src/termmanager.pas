//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit TermManager;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  Classes,
  SysUtils,
  Controls,
  DateUtils,
  Process,
  TypInfo,
  fpjson,
  jsonparser,
  OllamaManager,
  OllamaAgent,
  OllamaConsts,
  OllamaUtils,
  StringHelper,
  CheckUpdates;

type
  {%Region -fold Event handlers }

  TTermRouteEvent = procedure(Sender: TObject; const ALine, APayload: string; var AKind: TTermInputKind; var AAllow: boolean) of object;
  TTermOutputEvent = procedure(Sender: TObject; const AText: string; AIsStderr: boolean) of object;
  TTermAgentEvent = procedure(Sender: TObject; const AText: string) of object;
  TTermExitEvent = procedure(Sender: TObject; AExitCode: integer) of object;
  TTermVersionEvent = procedure(Sender: TObject) of object;
  TTermProjectEvent = procedure(Sender: TObject; const AAction, AValue: string; var AResult: string; var AAllow: boolean) of object;
  TTermLanguageEvent = procedure(Sender: TObject; const ALanguage: string) of object;

  {%EndRegion}

  { Foreground and background pair for a single badge style }
  TConsoleColorPair = class(TPersistent)
  private
    FBackground: TConsoleColor;
    FForeground: TConsoleColor;
  public
    constructor Create;
    procedure Assign(Source: TPersistent); override;
  published
    // Background color, ccBlack keeps the terminal default background
    property Background: TConsoleColor read FBackground write FBackground default ccBlack;
    // Foreground color for badge text
    property Foreground: TConsoleColor read FForeground write FForeground default ccWhite;
  end;

  { Colors used to highlight Markdown syntax in model responses }
  TMarkdownColorScheme = class(TPersistent)
  private
    FMarker: TConsoleColor;
    FBold: TConsoleColor;
    FItalic: TConsoleColor;
    FStrikethrough: TConsoleColor;
    FInlineCode: TConsoleColor;
    FFencedCode: TConsoleColor;
    FHighlight: TConsoleColor;
    FHeading: TConsoleColor;
    FQuote: TConsoleColor;
    FListMarker: TConsoleColor;
    FLinkText: TConsoleColor;
    FLinkUrl: TConsoleColor;
  public
    constructor Create;
    procedure Assign(Source: TPersistent); override;
  published
    // Markdown delimiters such as **, ` and ##
    property Marker: TConsoleColor read FMarker write FMarker default ccDarkGray;
    // Bold text
    property Bold: TConsoleColor read FBold write FBold default ccWhite;
    // Italic text
    property Italic: TConsoleColor read FItalic write FItalic default ccLightCyan;
    // Strikethrough text
    property Strikethrough: TConsoleColor read FStrikethrough write FStrikethrough default ccDarkGray;
    // Inline code text
    property InlineCode: TConsoleColor read FInlineCode write FInlineCode default ccLightGreen;
    // Highlighted text
    property Highlight: TConsoleColor read FHighlight write FHighlight default ccLightYellow;
    // Heading text
    property Heading: TConsoleColor read FHeading write FHeading default ccLightCyan;
    // Blockquote text
    property Quote: TConsoleColor read FQuote write FQuote default ccLightGray;
    // List markers
    property ListMarker: TConsoleColor read FListMarker write FListMarker default ccLightBlue;
    // Markdown link text, including square brackets
    property LinkText: TConsoleColor read FLinkText write FLinkText default ccLightCyan;
    // Markdown link URL, including parentheses
    property LinkUrl: TConsoleColor read FLinkUrl write FLinkUrl default ccLightBlue;
    // Fenced code block text
    property FencedCode: TConsoleColor read FFencedCode write FFencedCode default ccLightGreen;
  end;

  { Colors used for structured tool output }
  TToolOutputColorScheme = class(TPersistent)
  private
    FKey: TConsoleColor;
    FValue: TConsoleColor;
    FStringValue: TConsoleColor;
    FContent: TConsoleColor;
    FToolBadge: TConsoleColorPair;
    FToolReadOp: TConsoleColorPair;
    FToolWriteOp: TConsoleColorPair;
    FPreviewAdded: TConsoleColorPair;
    FPreviewRemoved: TConsoleColorPair;
    FPreviewLineNumber: TConsoleColorPair;
    FPreviewAddedMarker: TConsoleColorPair;
    FPreviewRemovedMarker: TConsoleColorPair;
    FPreviewText: TConsoleColor;
    procedure SetToolBadge(const AValue: TConsoleColorPair);
    procedure SetToolReadOp(const AValue: TConsoleColorPair);
    procedure SetToolWriteOp(const AValue: TConsoleColorPair);
    procedure SetPreviewAdded(const AValue: TConsoleColorPair);
    procedure SetPreviewRemoved(const AValue: TConsoleColorPair);
    procedure SetPreviewLineNumber(const AValue: TConsoleColorPair);
    procedure SetPreviewAddedMarker(const AValue: TConsoleColorPair);
    procedure SetPreviewRemovedMarker(const AValue: TConsoleColorPair);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    // JSON property names
    property Key: TConsoleColor read FKey write FKey default ccLightCyan;
    // Numeric and boolean values
    property Value: TConsoleColor read FValue write FValue default ccLightGray;
    // String values
    property StringValue: TConsoleColor read FStringValue write FStringValue default ccLightGray;
    // Text content and code
    property Content: TConsoleColor read FContent write FContent default ccLightBlue;
    // Badge style for tool call labels
    property ToolBadge: TConsoleColorPair read FToolBadge write SetToolBadge;
    // Badge style for READ and EXEC operations
    property ToolReadOp: TConsoleColorPair read FToolReadOp write SetToolReadOp;
    // Badge style for WRITE operations
    property ToolWriteOp: TConsoleColorPair read FToolWriteOp write SetToolWriteOp;
    // Background and text colors for added preview lines
    property PreviewAdded: TConsoleColorPair read FPreviewAdded write SetPreviewAdded;
    // Background and text colors for removed preview lines
    property PreviewRemoved: TConsoleColorPair read FPreviewRemoved write SetPreviewRemoved;
    // Colors for preview line numbers
    property PreviewLineNumber: TConsoleColorPair read FPreviewLineNumber write SetPreviewLineNumber;
    // Colors for added line markers
    property PreviewAddedMarker: TConsoleColorPair read FPreviewAddedMarker write SetPreviewAddedMarker;
    // Colors for removed line markers
    property PreviewRemovedMarker: TConsoleColorPair read FPreviewRemovedMarker write SetPreviewRemovedMarker;
    // Color for unchanged preview context lines
    property PreviewText: TConsoleColor read FPreviewText write FPreviewText default ccLightGray;
  end;

  { Full color palette used by TermManager output }
  TTermColorScheme = class(TPersistent)
  private
    FDefaultText: TConsoleColor;
    FThinkingText: TConsoleColor;
    FWelcomeBadge: TConsoleColorPair;
    FThinkingBadge: TConsoleColorPair;
    FErrorBadge: TConsoleColorPair;
    FWarnBadge: TConsoleColorPair;
    FAgentDoneBadge: TConsoleColorPair;
    FPromptInput: TConsoleColorPair;
    FLog: TConsoleColorPair;
    FToolOutput: TToolOutputColorScheme;
    FMarkdown: TMarkdownColorScheme;
    FPlanBadge: TConsoleColorPair;
    FPlanText: TConsoleColor;
    FPlanCompleted: TConsoleColor;
    procedure SetWelcomeBadge(const AValue: TConsoleColorPair);
    procedure SetThinkingBadge(const AValue: TConsoleColorPair);
    procedure SetErrorBadge(const AValue: TConsoleColorPair);
    procedure SetWarnBadge(const AValue: TConsoleColorPair);
    procedure SetAgentDoneBadge(const AValue: TConsoleColorPair);
    procedure SetPromptInput(const AValue: TConsoleColorPair);
    procedure SetLog(const AValue: TConsoleColorPair);
    procedure SetPlanBadge(const AValue: TConsoleColorPair);
    procedure SetMarkdown(const AValue: TMarkdownColorScheme);
    procedure SetToolOutput(const AValue: TToolOutputColorScheme);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
  published
    // Color of regular output such as prompt, model answers and command output
    property DefaultText: TConsoleColor read FDefaultText write FDefaultText default ccWhite;
    // Color of agent thinking text, shown between thinking badges
    property ThinkingText: TConsoleColor read FThinkingText write FThinkingText default ccLightGray;
    // Badge style for the welcome banner, empty background keeps terminal default
    property WelcomeBadge: TConsoleColorPair read FWelcomeBadge write SetWelcomeBadge;
    // Badge style for the [Thinking] label
    property ThinkingBadge: TConsoleColorPair read FThinkingBadge write SetThinkingBadge;
    // Badge style for error messages
    property ErrorBadge: TConsoleColorPair read FErrorBadge write SetErrorBadge;
    // Badge style for warning messages such as max steps reached
    property WarnBadge: TConsoleColorPair read FWarnBadge write SetWarnBadge;
    // Badge style for successful agent completion statistics
    property AgentDoneBadge: TConsoleColorPair read FAgentDoneBadge write SetAgentDoneBadge;
    // Style for the entire user input prompt and entered text
    property PromptInput: TConsoleColorPair read FPromptInput write SetPromptInput;
    // Style for agent log messages
    property Log: TConsoleColorPair read FLog write SetLog;
    // Provides color settings for Markdown syntax highlighting.
    property Markdown: TMarkdownColorScheme read FMarkdown write SetMarkdown;
    // Colors used to format tool arguments and results
    property ToolOutput: TToolOutputColorScheme read FToolOutput write SetToolOutput;
    // Badge style for plan status
    property PlanBadge: TConsoleColorPair read FPlanBadge write SetPlanBadge;
    // Color of active and pending plan steps
    property PlanText: TConsoleColor read FPlanText write FPlanText default ccWhite;
    // Color of previously completed steps and the final plan
    property PlanCompleted: TConsoleColor read FPlanCompleted write FPlanCompleted default ccDarkGray;
  end;

  { Shell history sharing options passed to the agent as context prelude }
  TAgentShellHistory = class(TPersistent)
  private
    FEnabled: boolean;
    FMaxEntries: integer;
    FMaxOutputBytes: integer;
    FClearOnAgentRun: boolean;
  public
    constructor Create;
    procedure Assign(Source: TPersistent); override;
  published
    // Share recent shell commands and their output with the agent
    property Enabled: boolean read FEnabled write FEnabled default False;
    // Maximum number of shell commands kept in the shared log
    property MaxEntries: integer read FMaxEntries write FMaxEntries default 10;
    // Maximum bytes captured per command output in the shared log
    property MaxOutputBytes: integer read FMaxOutputBytes write FMaxOutputBytes default 2048;
    // Clear the shell log after it has been passed to the agent
    property ClearOnAgentRun: boolean read FClearOnAgentRun write FClearOnAgentRun default True;
  end;

  { TCustomTermManager }
  TCustomTermManager = class(TComponent)
  private
    FPath: string;
    FAppName: string;
    FLanguages: TStringList;
    FLanguage: string;
    FOnLanguageChanged: TTermLanguageEvent;
    FSaveConfig: boolean;
    FPrompt: string;
    FStartupPrompt: string;
    FStartupMessage: string;
    FStartupCommand: string;
    FStartupScript: boolean;
    FBatchMode: boolean;
    FAgentResult: string;
    FAgentError: string;
    FWelcome: TCaption;
    FThinkingLabel: TCaption; // Label printed before agent thinking block, followed by a newline
    FShowThinking: boolean; // When False only the label is printed, thinking text is suppressed
    FKeepScrollPosition: boolean; // Keep the current viewport position while output is generated
    FCursorStyle: TTermCursorStyle;
    FShowAgentStats: boolean;
    FShowToolOutput: boolean;
    FPreviewReadLimit: integer;
    FShowToolWrite: boolean;
    FShowToolRead: boolean;
    FAgentStatsFormat: string;
    FToolCall: string; // Label printed on its own line before a tool call, {name} and {args} placeholders
    FLastCharWasNewLine: boolean; // True when last written char was CR or LF, used to keep prompt on fresh line
    FCurrentLineHasText: boolean; // True when the current output line contains text
    FLastLineWasBlank: boolean; // True when the last completed output line was empty
    FPreviousCharWasCR: boolean; // Tracks CRLF across separate output chunks
    FAnswerBlockStarted: boolean; // True after the first streamed answer chunk
    FStripEmoji: boolean; // Remove emoji and symbol chars that console fonts cannot render
    FStripSpecialChars: boolean; // Normalize text for terminal output
    FColorOutput: boolean; // Colorize badges and thinking text when console supports attributes
    FCurrentColor: TTermColor; // Currently active terminal text color
    FColors: TTermColorScheme; // Semantic color palette for output
    FDefaultModelLabel: TCaption; // Label used in the {info} badge when no model is selected
    FBuiltinCommands: TStringList;
    FHistory: TStringList;
    FHistoryMax: integer;
    FShellExec: string;
    FCommandShell: string;
    FCommandShellError: string;
    FCommandTimeout: integer;
    FEscDelay: integer;
    FEscPending: boolean;
    FEscTick: QWord;
    FExitEscPending: boolean;
    FExitEscTick: QWord;
    FAskUserInput: boolean;
    FAskUserCancelled: boolean;
    FUsePrefixes: boolean;
    FPowerShellPrefixEntered: boolean;
    FSearchPath: boolean;
    FRunning: boolean;
    FLastExitCode: integer;
    FAgent: TCustomOllamaAgent; // Attached agent used to answer agent-classified input
    FRestoringChat: boolean; // Prevents restored output from being recorded again
    FPrevAgentOnChunk: TAgentChunkEvent; // Previous agent handlers, restored when agent is detached
    FPrevAgentOnLog: TAgentLogEvent;
    FPrevAgentOnContextUsage: TAgentContextUsageEvent;
    FPrevAgentOnThinking: TAgentThinkingEvent;
    FPrevAgentOnToolCall: TAgentToolCallEvent;
    FPrevAgentOnToolPreview: TAgentToolPreviewEvent;
    FPrevAgentOnToolResult: TAgentToolResultEvent;
    FPrevAgentOnFinish: TAgentFinishEvent;
    FPrevAgentOnChatChanged: TNotifyEvent;
    FPrevAgentOnAskUser: TAgentAskUserEvent;
    FPrevAgentOnSuggestInput: TAgentSuggestInputEvent;
    FPrevAgentOnPlan: TAgentPlanEvent;
    FPendingSuggestedInput: string;
    FHasPendingSuggestedInput: boolean;
    FInThinking: boolean; // True while writing agent thinking before the first content chunk
    FFirstChunkSeen: boolean; // Set to True when the model produced its first chunk of any kind
    FFinishToolCalled: boolean; // Set to True when the model called the finish tool
    FWaitSlowHint: TCaption; // Shown when the agent is slow but the server is reachable
    FWaitServerDownHint: TCaption; // Shown when the agent is slow and the server is unreachable
    FWaitCheckDelayMs: integer; // Delay in ms before checking server reachability, zero disables the check
    FShellHistory: TAgentShellHistory; // Shell history sharing options for the agent context prelude
    FShellLog: TStringList; // Log entries encoded as "C\x01cmd\x01output" or "E\x01cmd\x01output"
    FCapturing: boolean; // True while collecting output of the current command
    FCaptureCommand: string;
    FCaptureOutput: string;
    FCaptureError: boolean;
    FOnRoute: TTermRouteEvent;
    FOnOutput: TTermOutputEvent;
    FOnAgentExecute: TTermAgentEvent;
    FOnExit: TTermExitEvent;
    FOnCheckVersion: TTermVersionEvent;
    FOnProjectCommand: TTermProjectEvent;
    FOnSettingsChanged: TNotifyEvent;
    // Ollama operation tracking for synchronous console commands
    FOllamaOpDone: boolean;
    FOllamaOpKind: TOllamaErrorKind;
    FOllamaOpError: string;
    FOllamaWaitModel: string;
    FOllamaPullPct: integer;
    FOllamaPullLastStep: integer;
    FOllamaPullStatus: string;
    FOllamaPullLineLength: integer;
    FStdOutPending: rawbytestring;
    FStdErrPending: rawbytestring;
    FSuppressChatOutput: boolean;
    FPendingOutputStart: SizeInt;
    FPendingScreenRow: integer;
    FPendingScreenCol: integer;
    FLastInputScreenCleared: boolean;
    FCurrentOutputMark: boolean;
    FCurrentToolName: string;
    FCurrentToolPrimaryArg: string;
    FCurrentToolArgsJson: string;
    FCurrentToolShowResult: boolean;
    FCurrentToolErrorShown: boolean;
    FCurrentToolPreviewReceived: boolean;
    FCurrentToolTemplateLine: integer;
    FCurrentToolIndex: integer;
    FCurrentToolCount: integer;
    FPendingToolResults: TStringList;
    FToolPreviewCount: integer;
    FAgentLogToolResult: boolean;
    FSettingsUpdateCount: integer;
    FSettingsLoaded: boolean;
    FMarkdownPending: string; // Holds an incomplete Markdown line between streamed chunks
    FMarkdownFencedCode: boolean; // True while the response is inside a fenced code block
    FMarkdownFenceChar: char;
    FUseStreamingMarkdown: boolean;
    FMarkdownStreamPending: string;
    FMarkdownStreamColor: TTermColor;
    FMarkdownStreamDelimiter: string;
    FMarkdownStreamLineStart: boolean;
    FMarkdownStreamCodeBlock: boolean;
    FMarkdownStreamFenceChar: char;
    FMarkdownStreamFenceLine: boolean;
    FMarkdownStreamQuoteLine: boolean;
    FMarkdownStreamAfterLinkLabel: boolean;
    FMarkdownStreamPrevChar: char;
    {$IFDEF WINDOWS}
    FScrollResumeKey: word; // Key that should be ignored when returning to the output
    FDefaultConsoleAttr: word;
    FDefaultConsoleAttrCaptured: boolean;
    FThinkingLines: TStringList; // Temporary thinking lines displayed in the console
    FThinkingRenderedLines: integer; // Number of currently rendered thinking lines
    FThinkingCurrentLineWidth: integer; // Current thinking line width in console columns
    FThinkingPreviousCR: boolean; // Tracks CRLF across separate thinking chunks
    FPendingOutput: TStringList; // Output chunks waiting for the viewport to return
    // Adds temporary thinking text to the visible rolling buffer
    procedure UpdateThinkingWindow(const AText: string);
    // Redraws the temporary thinking lines
    procedure RenderThinkingWindow;
    // Removes temporary thinking lines from the console
    procedure ClearThinkingWindow;
    // Writes buffered output when the viewport reaches the output cursor
    procedure FlushPendingOutput;
    // Moves the viewport to the current output cursor
    procedure EnsureOutputVisible;
  {$ENDIF}
    procedure SetLanguages(const AValue: TStringList);
    procedure SetLanguage(const AValue: string);
    procedure SetPath(const AValue: string);
    procedure SetAgent(const AValue: TCustomOllamaAgent);
    procedure SetShellExec(const AValue: string);
    procedure SetHistory(const AValue: TStringList);
    procedure SetColors(const AValue: TTermColorScheme);
    procedure SetShellHistory(const AValue: TAgentShellHistory);
    procedure SetKeepScrollPosition(AValue: boolean);
    procedure SetEscDelay(AValue: integer);
    procedure SetShowThinking(AValue: boolean);
    procedure SetShowAgentStats(AValue: boolean);
    procedure SetShowToolOutput(AValue: boolean);
    procedure SetShowToolRead(AValue: boolean);
    procedure SetShowToolWrite(AValue: boolean);
    procedure SetPreviewReadLimit(AValue: integer);
    procedure SetCommandTimeout(AValue: integer);
    procedure SetAgentStatsFormat(const AValue: string);
    procedure SetPrompt(const AValue: string);
    procedure SetThinkingLabel(const AValue: TCaption);
    procedure SetToolCall(const AValue: string);
    // Processes streamed Markdown output without waiting for complete lines
    procedure ProcessMarkdownStream(const AText: string; AFinal: boolean = False);
    // Switches the active agent chat and restores its terminal state
    function SwitchActiveChat(ADelta: integer; AAllowArchived: boolean = False): boolean;
    // Switches the active project and restores its terminal state
    function SwitchActiveProject(ADelta: integer): boolean;
    // Shows the welcome banner when the active chat is empty
    procedure ShowWelcomeBanner;
    // Moves the active chat in the list
    function MoveActiveChat(ADelta: integer): boolean;
    // Appends terminal text to the active chat transcript
    procedure AppendChatOutput(const AText: string);
    // Updates the logical output line state
    procedure TrackOutputState(const AText: string);
    // Ensures that output starts on a new line
    procedure EnsureNewLine;
    // Ensures exactly one blank line before the next output block
    procedure EnsureBlankLine;
    // Starts a new logical output block with a blank line separator
    procedure BeginOutputBlock;
    // Handles short and full help commands
    procedure HandleHelpCommand(const ASection: string);
    // Handles set <name> <value>
    procedure HandleSetCommand(const AArg: string);
    // Creates or clears a manually defined execution plan
    procedure HandleSetPlan(const AFirstLine: string);
    // Handles get <name>
    procedure HandleGetCommand(const AArg: string);
    // Displays the complete system prompt for the current agent state
    procedure HandleActualSystemPromptCommand;
    // Handles models, queries OllamaManager for available models
    procedure HandleModelsCommand(const AArg: string);
    // Dispatches a project command to the application
    procedure HandleProjectCommand(const AAction, AValue: string);
    // Handles Agent Skills management commands
    procedure HandleSkillCommand(const AAction, AValue: string);
    // Formats skill search JSON into readable Markdown
    function FormatSkillSearchResults(const AQuery, AJson: string): string;
    // Formats skill fetch JSON into readable Markdown
    function FormatSkillFetchResult(const AJson: string): string;
    // Dispatches ollama <subcommand> to the API-backed implementation
    procedure HandleOllamaCommand(const AArg: string);
    // Handles the ollama list command
    procedure HandleOllamaList;
    // Handles the ollama ps command
    procedure HandleOllamaPs;
    // Handles the ollama show command for a model
    procedure HandleOllamaShow(const AModel: string);
    // Runs a model performance test and displays generation statistics
    procedure HandleOllamaTest(const AModel: string);
    // Handles pulling a model from the Ollama registry
    procedure HandleOllamaPull(const AModel: string);
    // Handles removing a local model
    procedure HandleOllamaRm(const AModel: string);
    // Handles stopping a running model
    procedure HandleOllamaStop(const AModel: string);
    // Handles loading a model into memory
    procedure HandleOllamaLoad(const AModel: string);
    // Handles unloading a model from memory
    procedure HandleOllamaUnload(const AModel: string);
    // Handles copying a model to another name
    procedure HandleOllamaCopy(const ASource, ADest: string);
    // Handles creating a model from a Modelfile
    procedure HandleOllamaCreate(const AName, AFile: string);
    // Handles displaying the Ollama version
    procedure HandleOllamaVersion;
    // Temporary event handlers used while a command is in flight
    procedure HandleOllamaConnected(Sender: TObject);
    // Handles model list changes after the initial refresh
    procedure HandleOllamaModelsRefreshed(Sender: TObject; const OldModels, NewModels: TStringList);
    // Handles an Ollama operation error
    procedure HandleOllamaError(Sender: TObject; Kind: TOllamaErrorKind; const ModelName, Msg: string);
    // Handles model download progress updates
    procedure HandleOllamaPullProgress(Sender: TObject; const ModelName, Status: string; Completed, Total: int64; Percent: integer);
    // Pumps sync events until the pending ollama operation finishes or times out
    function WaitOllamaOp(ATimeoutMs: integer): boolean;
    // Reads a small text file as string, returns empty when read fails
    function ReadSmallTextFile(const APath: string): string;
    // Formats a byte count as human-readable string like "23.4 GB"
    function BytesToHumanText(const ABytes: int64): string;
    // Restores terminal input history from the chat conversation when missing
    procedure RestoreTerminalHistory;
    // Removes the last terminal input and its conversation exchange
    function RemoveLastInput: boolean;
    // Asks the user to confirm chat deletion
    function ConfirmDeleteChat(const AChatName: string): boolean;
    // Notifies listeners when persistent settings change
    procedure DoSettingsChanged;
  protected
    // Clears agent reference when it is removed at runtime
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    // Applies a semantic color to subsequent output, no-op on non-Windows
    procedure SetColor(AColor: TTermColor); virtual;
    // Replays previously captured chat output to the terminal
    procedure ReplayChatOutput(const AText: string);
    // Returns Path or process current directory when Path is empty
    function GetEffectivePath: string; virtual;
    // Returns the shell executable associated with a prefix symbol
    function GetShellByPrefix(APrefix: char): string;
    // Returns the prompt symbol for the currently selected shell
    function GetShellSymbol: string;
    // Returns prompt text with {path} placeholder replaced by Path
    function GetPromptText: string; virtual;
    // Fires route event so host can approve or change classification
    procedure DoRoute(const ALine, APayload: string; var AKind: TTermInputKind; var AAllow: boolean); virtual;
    // Writes text to console and fires output event
    procedure DoOutput(const AText: string; AIsStderr: boolean); virtual;
    // Fires agent execution event; host runs agent synchronously inside
    procedure DoAgentExecute(const AText: string); virtual;
    // Fires exit event when main loop terminates
    procedure DoExit(AExitCode: integer); virtual;
    // Classifies input using prefixes, builtins and external search
    function ClassifyLine(const ALine: string; out APayload: string): TTermInputKind; virtual;
    // Handles builtin commands like cd, cls, help, exit
    procedure HandleBuiltin(const ALine: string); virtual;
    // Runs external command, streams output, returns exit code
    function ExecuteCommand(const ACommand: string): integer; virtual;
    // Consumes Esc or Ctrl+C without removing pending keyboard input
    function CheckAndConsumeCancel: boolean;
    // Reads one line from user with editing and history
    function ReadLine: string; virtual;
    // Appends a line to history respecting HistoryMax
    procedure AddToHistory(const ALine: string); virtual;
    // Returns True if name is a known shell builtin or PATH executable
    function IsExternalCommand(const AName: string): boolean; virtual;
    // Detects CMD command groups and shell operators
    function IsCmdCommand(const ACommand: string): boolean;
    // Returns True if the command is a known Unix shell builtin
    function IsUnixCommand(const ACommand: string): boolean;
    // Detects PowerShell commands and syntax
    function IsPowerShellCommand(const ACommand: string): boolean;
    // Converts OEM-encoded shell output to UTF-8 and prints it
    procedure PumpOutput(const AData: rawbytestring; AIsStderr: boolean; AFinal: boolean = False); virtual;
    // Redirects agent streamed chunks to console output
    procedure HandleAgentChunk(Sender: TObject; const AText: string);
    // Closes the active thinking block with a trailing blank line
    procedure CloseThinking;
    // Prints agent log lines in thinking color
    procedure HandleAgentLog(Sender: TObject; const AText: string);
    // Refreshes context indicators after agent usage changes
    procedure HandleAgentContextUsage(Sender: TObject; AUsed, ATotal: integer);
    // Redirects agent thinking chunks to console output with a label
    procedure HandleAgentThinking(Sender: TObject; const AText: string);
    // Handles a tool call and displays its header and arguments.
    procedure HandleAgentToolCall(Sender: TObject; const AName, AArgsJson: string; AIndex, ACount: integer);
    // Displays the preview generated by a file tool.
    procedure HandleAgentToolPreview(Sender: TObject; const AName, APreview: string);
    // Handles a tool result and displays its output.
    procedure HandleAgentToolResult(Sender: TObject; const AName, AResult: string);
    // Displays the current execution plan after a successful plan transition
    procedure HandleAgentPlan(Sender: TObject; const AOperation, APlanJson, ACompletedStepId: string; APlanCompleted: boolean);
    // Writes or resumes the tool call template.
    procedure WriteToolHeader(const AName, AArgsJson: string; AIndex, ACount: integer; AStartLine: integer = 0;
      const APlaceholder: string = string.Empty; const APlaceholderText: string = string.Empty; APlaceholderError: boolean = False);
    // Writes tool arguments in compact or full format.
    procedure WriteToolArguments(const AArgsJson: string);
    // Writes formatted JSON using tool output colors
    procedure WriteToolJson(const AJson: string);
    // Writes the tool preview using the configured line colors.
    procedure WriteToolPreview(const APreview: string);
    // Render tool errors with separate colors for the error type and message
    procedure WriteToolErrorPreview(const APreview: string);
    // Writes the tool result in compact or full format.
    procedure WriteToolResult(const AName, AResult: string);
    // Finalizes console line after agent run
    procedure HandleAgentFinish(Sender: TObject; AReason: TAgentFinishReason; const AAnswer, AErrorMsg: string);
    // Restores terminal output after the active chat changes
    procedure HandleAgentChatChanged(Sender: TObject);
    // Records a shell command and its output for sharing with the agent
    procedure RecordShellOperation(const ACommand, AOutput: string; AIsError: boolean); virtual;
    // Builds formatted shell context string from the recorded operations
    function BuildShellContext: string; virtual;
    // Returns True for cls, clear, exit and quit which should not be logged
    function IsMetaCommand(const ACommand: string): boolean; virtual;
    // Returns True for commands that control the chat interface
    function IsChatControlCommand(const ACommand: string): boolean; virtual;
    // Prompts the user with a question and returns the typed answer
    procedure HandleAgentAskUser(Sender: TObject; const AQuestion: string; var AAnswer: string; var AAllow: boolean);
    // Receives text suggested for the terminal input field
    procedure HandleAgentSuggestInput(Sender: TObject; const AText: string);
    // Processes streamed model output with Markdown syntax highlighting
    procedure ProcessMarkdownChunk(const AText: string; AFinal: boolean = False; ABaseColor: TTermColor = tcDefault);
    // Processes one complete Markdown line
    procedure ProcessMarkdownLine(const ALine: string; ABaseColor: TTermColor = tcDefault);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // Saves component configuration
    function SaveConfiguration: boolean;
    // Loads component settings
    function LoadConfiguration: boolean;
    // Suspends settings notifications while configuration is being loaded or updated
    procedure BeginSettingsUpdate;
    // Resumes settings notifications after configuration loading or updating
    procedure EndSettingsUpdate;

    // Starts the interactive loop and blocks until exit
    procedure Run; virtual;
    // Requests the loop to stop after current iteration
    procedure Stop; virtual;
    // Updates the native terminal window title with the current directory
    procedure UpdateConsoleTitle;
    // Resets the pending Escape key state
    procedure ResetEscPending;
    // Configures a script file for one-shot execution
    function SetStartupScript(const AFileName: string; out AErrorMsg: string): boolean;
    // Writes raw text without line ending, flushes for streaming output
    procedure WriteText(const AText: string; AIsStderr: boolean = False); virtual;
    // Writes text followed by a line ending, flushes immediately
    procedure WriteLine(const AText: string; AIsStderr: boolean = False); virtual;
    // Restores terminal buffers and output of the active chat
    procedure RestoreActiveChat;
    // Clears terminal and shell buffers of the active chat
    procedure ClearChatBuffers(AClearTerminalHistory: boolean = True);
    // Sets the terminal cursor shape using ANSI escape sequences
    procedure SetCursorStyle(AStyle: TTermCursorStyle);

    property Path: string read FPath write SetPath;
    property EffectivePath: string read GetEffectivePath;
    property AppName: string read FAppName write FAppName;
    property Languages: TStringList read FLanguages write SetLanguages;
    property Language: string read FLanguage write SetLanguage;
    property OnLanguageChanged: TTermLanguageEvent read FOnLanguageChanged write FOnLanguageChanged;
    property SaveConfig: boolean read FSaveConfig write FSaveConfig default True;
    property OnSettingsChanged: TNotifyEvent read FOnSettingsChanged write FOnSettingsChanged;
    property Prompt: string read FPrompt write SetPrompt;
    property StartupPrompt: string read FStartupPrompt write FStartupPrompt;
    property StartupMessage: string read FStartupMessage write FStartupMessage;
    property BatchMode: boolean read FBatchMode write FBatchMode default False;
    property AgentResult: string read FAgentResult;
    property AgentError: string read FAgentError;
    property Welcome: TCaption read FWelcome write FWelcome;
    property ThinkingLabel: TCaption read FThinkingLabel write SetThinkingLabel;
    property ShowThinking: boolean read FShowThinking write SetShowThinking default False;
    property KeepScrollPosition: boolean read FKeepScrollPosition write SetKeepScrollPosition default True;
    property CursorStyle: TTermCursorStyle read FCursorStyle write SetCursorStyle;
    property ShowAgentStats: boolean read FShowAgentStats write SetShowAgentStats default True;
    property ShowToolOutput: boolean read FShowToolOutput write SetShowToolOutput default False;
    property PreviewReadLimit: integer read FPreviewReadLimit write SetPreviewReadLimit default 320;
    property ShowToolWrite: boolean read FShowToolWrite write SetShowToolWrite default True;
    property ShowToolRead: boolean read FShowToolRead write SetShowToolRead default False;
    property AgentStatsFormat: string read FAgentStatsFormat write SetAgentStatsFormat;
    property ToolCall: string read FToolCall write SetToolCall;
    property StripEmoji: boolean read FStripEmoji write FStripEmoji default True;
    property StripSpecialChars: boolean read FStripSpecialChars write FStripSpecialChars default True;
    property ColorOutput: boolean read FColorOutput write FColorOutput default True;
    property Colors: TTermColorScheme read FColors write SetColors;
    property DefaultModelLabel: TCaption read FDefaultModelLabel write FDefaultModelLabel;
    property WaitSlowHint: TCaption read FWaitSlowHint write FWaitSlowHint;
    property WaitServerDownHint: TCaption read FWaitServerDownHint write FWaitServerDownHint;
    property WaitCheckDelayMs: integer read FWaitCheckDelayMs write FWaitCheckDelayMs default 10000;
    property BuiltinCommands: TStringList read FBuiltinCommands;
    property HistoryMax: integer read FHistoryMax write FHistoryMax default 1000;
    property ShellExec: string read FShellExec write SetShellExec;
    property CommandTimeout: integer read FCommandTimeout write SetCommandTimeout default 0;
    property EscDelay: integer read FEscDelay write SetEscDelay default 1000;
    property UsePrefixes: boolean read FUsePrefixes write FUsePrefixes default True;
    property ShellHistory: TAgentShellHistory read FShellHistory write SetShellHistory;
    property SearchPath: boolean read FSearchPath write FSearchPath default True;
    property LastExitCode: integer read FLastExitCode;
    property History: TStringList read FHistory write SetHistory;
    property Running: boolean read FRunning;
    property OnRoute: TTermRouteEvent read FOnRoute write FOnRoute;
    property OnOutput: TTermOutputEvent read FOnOutput write FOnOutput;
    property OnAgentExecute: TTermAgentEvent read FOnAgentExecute write FOnAgentExecute;
    property OnCheckVersion: TTermVersionEvent read FOnCheckVersion write FOnCheckVersion;
    property OnExit: TTermExitEvent read FOnExit write FOnExit;
    property OnProjectCommand: TTermProjectEvent read FOnProjectCommand write FOnProjectCommand;
    property Agent: TCustomOllamaAgent read FAgent write SetAgent;
  end;

  { TTermManager }
  TTermManager = class(TCustomTermManager)
  published
    // Agent component that handles agent-classified input, leave empty to disable
    property Agent;
    // Application name displayed in the terminal title
    property AppName;
    // Automatically save and load component configuration
    property SaveConfig;
    // Working directory for shell commands and agent file tools, empty uses process cwd
    property Path;
    // Prompt template, supports {path}, {shell}, {model}, {chat}, {chatindex}, {plan}, context and usage placeholders
    property Prompt;
    // Multi-line banner printed once before the first prompt
    property Welcome;
    // Line printed before agent reasoning block, for example [Thinking]
    property ThinkingLabel;
    // Show agent reasoning text; when False only ThinkingLabel is printed
    property ShowThinking;
    // Completion statistics template; supports {duration}, {ops}, {tool_count}, {tool_duration}, {thinking_count}, {thinking_duration}, {answer_count}, {answer_duration}
    property ShowAgentStats;
    // Show previews of content read by tools
    property ShowToolRead;
    // Show previews of file changes made by tools
    property ShowToolWrite;
    // Show detailed tool arguments and results
    property ShowToolOutput;
    // Maximum length of Read tool previews, 0 means unlimited
    property PreviewReadLimit;
    // Completion badge format with the following placeholders:
    // {duration}, {ops}, {tool_count}, {tool_duration}
    // {thinking_count}, {thinking_duration}, {answer_count}, {answer_duration}
    // {prompt_tokens}, {eval_tokens}, {total_tokens}, {cached_tokens}
    // {context_used}, {context_total}
    // {prompt_duration}, {eval_duration}, {model_duration}, {load_duration}
    // {prompt_speed}, {eval_speed}
    property AgentStatsFormat;
    // Tool call template with {op}, {name}, {target}, {args}, {result} and JSON field placeholders
    property ToolCall;
    // Strip emoji and unsupported symbol ranges that plain console fonts cannot render
    property StripEmoji;
    // Normalize text for terminal output
    property StripSpecialChars;
    // Colorize badges and thinking text when console supports attributes
    property ColorOutput;
    // Semantic color palette for output, expand to customize each role
    property Colors;
    // Label shown in the {info} badge when no model is selected
    property DefaultModelLabel;
    // Hint shown when the agent waits longer than a second with reachable server
    property WaitSlowHint;
    // Hint shown when the agent waits longer than a second with unreachable server
    property WaitServerDownHint;
    // Delay in ms before checking server reachability, 0 disables the check
    property WaitCheckDelayMs;
    // Commands executed internally without invoking the shell, extend to add your own
    property BuiltinCommands;
    // Maximum number of input lines kept in history, oldest are dropped first
    property HistoryMax;
    // Shell executable used to run external commands, defaults to cmd.exe
    property ShellExec;
    // Timeout in milliseconds for user-typed external commands, zero means no limit
    property CommandTimeout;
    // Delay in milliseconds for the second Esc press to cancel
    property EscDelay;
    // Enable ! and ? prefixes to force command or agent routing
    property UsePrefixes;
    // Pass recent shell commands to the agent, expand to adjust log limits
    property ShellHistory;
    // Also detect PATH executables and known shell builtins when classifying input
    property SearchPath;
    // Preserve the current console viewport while generating output
    property KeepScrollPosition;
    // Terminal cursor style
    property CursorStyle;
    // Fires before routing each input, host can approve, reject or reclassify it
    property OnRoute;
    // Fires for every chunk of command output, useful for logging or filtering
    property OnOutput;
    // Fires when input is classified as agent text and no Agent is attached
    property OnAgentExecute;
    // Fires when the interactive loop terminates, receives last command exit code
    property OnExit;
    // Event triggered when the version check is requested
    property OnCheckVersion;
    // Event triggered when a project management command is executed
    property OnProjectCommand;
    // Fired when a persistent setting is changed
    property OnSettingsChanged;
    // Fired when the selected application language changes
    property OnLanguageChanged;
  end;

implementation

uses AgentConfig, Settings;

  {%Region -fold TAgentShellHistory }

constructor TAgentShellHistory.Create;
begin
  inherited Create;
  FEnabled := False;
  FMaxEntries := 10;
  FMaxOutputBytes := 2048;
  FClearOnAgentRun := True;
end;

procedure TAgentShellHistory.Assign(Source: TPersistent);
var
  Src: TAgentShellHistory;
begin
  if Source is TAgentShellHistory then
  begin
    Src := TAgentShellHistory(Source);
    FEnabled := Src.FEnabled;
    FMaxEntries := Src.FMaxEntries;
    FMaxOutputBytes := Src.FMaxOutputBytes;
    FClearOnAgentRun := Src.FClearOnAgentRun;
  end
  else
    inherited Assign(Source);
end;

{%EndRegion}

{%Region -fold TConsoleColorPair }

constructor TConsoleColorPair.Create;
begin
  inherited Create;
  FBackground := ccBlack;
  FForeground := ccWhite;
end;

procedure TConsoleColorPair.Assign(Source: TPersistent);
var
  Src: TConsoleColorPair;
begin
  if Source is TConsoleColorPair then
  begin
    Src := TConsoleColorPair(Source);
    FBackground := Src.FBackground;
    FForeground := Src.FForeground;
  end
  else
    inherited Assign(Source);
end;

{%EndRegion}

{%Region -fold TMarkdownColorScheme }

constructor TMarkdownColorScheme.Create;
begin
  inherited Create;
  FMarker := ccDarkGray;
  FBold := ccLightBlue;
  FItalic := ccLightMagenta;
  FStrikethrough := ccDarkGray;
  FInlineCode := ccLightGreen;
  FHighlight := ccLightYellow;
  FHeading := ccLightYellow;
  FQuote := ccLightGray;
  FListMarker := ccLightBlue;
  FLinkText := ccLightCyan;
  FLinkUrl := ccLightBlue;
  FFencedCode := ccLightGray;
end;

procedure TMarkdownColorScheme.Assign(Source: TPersistent);
var
  Src: TMarkdownColorScheme;
begin
  if Source is TMarkdownColorScheme then
  begin
    Src := TMarkdownColorScheme(Source);
    FMarker := Src.FMarker;
    FBold := Src.FBold;
    FItalic := Src.FItalic;
    FStrikethrough := Src.FStrikethrough;
    FInlineCode := Src.FInlineCode;
    FHighlight := Src.FHighlight;
    FHeading := Src.FHeading;
    FQuote := Src.FQuote;
    FListMarker := Src.FListMarker;
    FLinkText := Src.FLinkText;
    FLinkUrl := Src.FLinkUrl;
    FFencedCode := Src.FFencedCode;
  end
  else
    inherited Assign(Source);
end;

{%EndRegion}

{%Region -fold TToolOutputColorScheme }

constructor TToolOutputColorScheme.Create;
begin
  inherited Create;
  FKey := ccLightCyan;
  FValue := ccLightGray;
  FStringValue := ccLightGray;
  FContent := ccLightBlue;

  FToolBadge := TConsoleColorPair.Create;
  FToolBadge.Background := ccBlue;
  FToolBadge.Foreground := ccWhite;

  FToolReadOp := TConsoleColorPair.Create;
  FToolReadOp.Background := ccYellow;
  FToolReadOp.Foreground := ccBlack;

  FToolWriteOp := TConsoleColorPair.Create;
  FToolWriteOp.Background := ccRed;
  FToolWriteOp.Foreground := ccWhite;

  FPreviewAdded := TConsoleColorPair.Create;
  FPreviewAdded.Background := ccBlack;
  FPreviewAdded.Foreground := ccLightGreen;

  FPreviewRemoved := TConsoleColorPair.Create;
  FPreviewRemoved.Background := ccBlack;
  FPreviewRemoved.Foreground := ccLightRed;

  FPreviewLineNumber := TConsoleColorPair.Create;
  FPreviewLineNumber.Background := ccBlack;
  FPreviewLineNumber.Foreground := ccDarkGray;

  FPreviewAddedMarker := TConsoleColorPair.Create;
  FPreviewAddedMarker.Background := ccGreen;
  FPreviewAddedMarker.Foreground := ccWhite;

  FPreviewRemovedMarker := TConsoleColorPair.Create;
  FPreviewRemovedMarker.Background := ccRed;
  FPreviewRemovedMarker.Foreground := ccWhite;

  FPreviewText := ccLightGray;
end;

destructor TToolOutputColorScheme.Destroy;
begin
  FToolBadge.Free;
  FToolReadOp.Free;
  FToolWriteOp.Free;
  FPreviewAdded.Free;
  FPreviewRemoved.Free;
  FPreviewLineNumber.Free;
  FPreviewAddedMarker.Free;
  FPreviewRemovedMarker.Free;
  inherited Destroy;
end;

procedure TToolOutputColorScheme.Assign(Source: TPersistent);
var
  Src: TToolOutputColorScheme;
begin
  if Source is TToolOutputColorScheme then
  begin
    Src := TToolOutputColorScheme(Source);
    FKey := Src.FKey;
    FValue := Src.FValue;
    FStringValue := Src.FStringValue;
    FContent := Src.FContent;
    FToolBadge.Assign(Src.FToolBadge);
    FToolReadOp.Assign(Src.FToolReadOp);
    FToolWriteOp.Assign(Src.FToolWriteOp);
    FPreviewAdded.Assign(Src.FPreviewAdded);
    FPreviewRemoved.Assign(Src.FPreviewRemoved);
    FPreviewLineNumber.Assign(Src.FPreviewLineNumber);
    FPreviewAddedMarker.Assign(Src.FPreviewAddedMarker);
    FPreviewRemovedMarker.Assign(Src.FPreviewRemovedMarker);
    FPreviewText := Src.FPreviewText;
  end
  else
    inherited Assign(Source);
end;

procedure TToolOutputColorScheme.SetToolBadge(const AValue: TConsoleColorPair);
begin
  FToolBadge.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetToolReadOp(const AValue: TConsoleColorPair);
begin
  FToolReadOp.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetToolWriteOp(const AValue: TConsoleColorPair);
begin
  FToolWriteOp.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetPreviewAdded(const AValue: TConsoleColorPair);
begin
  FPreviewAdded.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetPreviewRemoved(const AValue: TConsoleColorPair);
begin
  FPreviewRemoved.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetPreviewLineNumber(const AValue: TConsoleColorPair);
begin
  FPreviewLineNumber.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetPreviewAddedMarker(const AValue: TConsoleColorPair);
begin
  FPreviewAddedMarker.Assign(AValue);
end;

procedure TToolOutputColorScheme.SetPreviewRemovedMarker(const AValue: TConsoleColorPair);
begin
  FPreviewRemovedMarker.Assign(AValue);
end;

{%EndRegion}

{%Region -fold TTermColorScheme }

constructor TTermColorScheme.Create;
begin
  inherited Create;
  FDefaultText := ccWhite;
  FThinkingText := ccDarkGray;
  FWelcomeBadge := TConsoleColorPair.Create;
  FWelcomeBadge.Background := ccBlack;
  FWelcomeBadge.Foreground := ccLightGray;
  FThinkingBadge := TConsoleColorPair.Create;
  FThinkingBadge.Background := ccDarkGray;
  FThinkingBadge.Foreground := ccWhite;
  FErrorBadge := TConsoleColorPair.Create;
  FErrorBadge.Background := ccRed;
  FErrorBadge.Foreground := ccWhite;
  FWarnBadge := TConsoleColorPair.Create;
  FWarnBadge.Background := ccYellow;
  FWarnBadge.Foreground := ccWhite;
  FAgentDoneBadge := TConsoleColorPair.Create;
  FAgentDoneBadge.Background := ccYellow;
  FAgentDoneBadge.Foreground := ccBlack;
  FPromptInput := TConsoleColorPair.Create;
  FPromptInput.Background := ccBlack;
  FPromptInput.Foreground := ccWhite;
  FLog := TConsoleColorPair.Create;
  FLog.Background := ccBlack;
  FLog.Foreground := ccCyan;
  FPlanBadge := TConsoleColorPair.Create;
  FPlanBadge.Background := ccGreen;
  FPlanBadge.Foreground := ccWhite;
  FPlanText := ccWhite;
  FPlanCompleted := ccDarkGray;
  FMarkdown := TMarkdownColorScheme.Create;
  FToolOutput := TToolOutputColorScheme.Create;
end;

destructor TTermColorScheme.Destroy;
begin
  FWelcomeBadge.Free;
  FThinkingBadge.Free;
  FErrorBadge.Free;
  FWarnBadge.Free;
  FAgentDoneBadge.Free;
  FPromptInput.Free;
  FLog.Free;
  FPlanBadge.Free;
  FMarkdown.Free;
  FToolOutput.Free;
  inherited Destroy;
end;

procedure TTermColorScheme.Assign(Source: TPersistent);
var
  Src: TTermColorScheme;
begin
  if Source is TTermColorScheme then
  begin
    Src := TTermColorScheme(Source);
    FDefaultText := Src.FDefaultText;
    FThinkingText := Src.FThinkingText;
    FWelcomeBadge.Assign(Src.FWelcomeBadge);
    FThinkingBadge.Assign(Src.FThinkingBadge);
    FErrorBadge.Assign(Src.FErrorBadge);
    FWarnBadge.Assign(Src.FWarnBadge);
    FAgentDoneBadge.Assign(Src.FAgentDoneBadge);
    FPromptInput.Assign(Src.FPromptInput);
    FLog.Assign(Src.FLog);
    FPlanBadge.Assign(Src.FPlanBadge);
    FPlanText := Src.FPlanText;
    FPlanCompleted := Src.FPlanCompleted;
    FMarkdown.Assign(Src.FMarkdown);
    FToolOutput.Assign(Src.FToolOutput);
  end
  else
    inherited Assign(Source);
end;

procedure TTermColorScheme.SetWelcomeBadge(const AValue: TConsoleColorPair);
begin
  FWelcomeBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetThinkingBadge(const AValue: TConsoleColorPair);
begin
  FThinkingBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetErrorBadge(const AValue: TConsoleColorPair);
begin
  FErrorBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetWarnBadge(const AValue: TConsoleColorPair);
begin
  FWarnBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetAgentDoneBadge(const AValue: TConsoleColorPair);
begin
  FAgentDoneBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetPromptInput(const AValue: TConsoleColorPair);
begin
  FPromptInput.Assign(AValue);
end;

procedure TTermColorScheme.SetLog(const AValue: TConsoleColorPair);
begin
  FLog.Assign(AValue);
end;

procedure TTermColorScheme.SetPlanBadge(const AValue: TConsoleColorPair);
begin
  FPlanBadge.Assign(AValue);
end;

procedure TTermColorScheme.SetMarkdown(const AValue: TMarkdownColorScheme);
begin
  FMarkdown.Assign(AValue);
end;

procedure TTermColorScheme.SetToolOutput(const AValue: TToolOutputColorScheme);
begin
  FToolOutput.Assign(AValue);
end;

{%EndRegion}

{%Region -fold TCustomTermManager }

constructor TCustomTermManager.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAppName := string.Empty;
  FLanguages := TStringList.Create;
  FLanguages.CaseSensitive := False;
  FLanguage := string.Empty;
  FOnLanguageChanged := nil;
  FSettingsLoaded := False;
  FSaveConfig := True;
  // Empty Path means "use process current directory" at runtime
  FPath := '';
  FPrompt := '{path}{shell}> ';
  FWelcome := '';
  FThinkingLabel := '[Thinking]';
  FShowThinking := False;
  FKeepScrollPosition := True;
  FShowAgentStats := True;
  FShowToolOutput := False;
  FPreviewReadLimit := 320;
  FShowToolWrite := True;
  FShowToolRead := False;
  FAgentStatsFormat :=
    '[DONE] {duration} {eval_speed}tok/s {total_tokens}/{context_used}/{context_total} | {ops} ops | Tools: {tool_count}/{tool_duration} | Thinking: {thinking_count}/{thinking_duration} | Answers: {answer_count}/{answer_duration}';
  FToolCall := '{op}{name} {target}' + LineEnding + '{preview}' + LineEnding + '{args}' + LineEnding + '{result}';
  FLastCharWasNewLine := True;
  FCurrentLineHasText := False;
  FLastLineWasBlank := True;
  FPreviousCharWasCR := False;
  FAnswerBlockStarted := False;
  FStripEmoji := True;
  FStripSpecialChars := True;
  FColorOutput := True;
  FCurrentColor := tcDefault;
  FColors := TTermColorScheme.Create;
  FDefaultModelLabel := 'plainconsole';
  FAgent := nil;
  FPendingScreenRow := -1;
  FPendingScreenCol := -1;
  FLastInputScreenCleared := False;
  FCurrentOutputMark := False;
  FPendingToolResults := TStringList.Create;
  FCurrentToolTemplateLine := -1;
  FCurrentToolIndex := 1;
  FCurrentToolCount := 1;
  FToolPreviewCount := 0;
  {$IFDEF WINDOWS}
  FDefaultConsoleAttr := 0;
  FDefaultConsoleAttrCaptured := False;
  FThinkingLines := TStringList.Create;
  FThinkingRenderedLines := 0;
  FThinkingCurrentLineWidth := 0;
  FThinkingPreviousCR := False;
  FPendingOutput := TStringList.Create;
  {$ENDIF}
  FPrevAgentOnChunk := nil;
  FPrevAgentOnThinking := nil;
  FPrevAgentOnToolCall := nil;
  FPrevAgentOnToolResult := nil;
  FPrevAgentOnFinish := nil;
  FPrevAgentOnAskUser := nil;
  FPrevAgentOnContextUsage := nil;
  FPrevAgentOnPlan := nil;
  FInThinking := False;
  FFirstChunkSeen := False;
  FFinishToolCalled := False;
  FWaitSlowHint := 'Waiting for response, the model may be loading weights on the first call, please wait...';
  FWaitServerDownHint := 'Waiting but server appears unreachable, check Ollama address with "set baseurl <url>"';
  FWaitCheckDelayMs := 10000;
  FBuiltinCommands := TStringList.Create;
  FBuiltinCommands.Add('cd');
  FBuiltinCommands.Add('pwd');
  FBuiltinCommands.Add('cls');
  FBuiltinCommands.Add('new');
  FBuiltinCommands.Add('clear');
  FBuiltinCommands.Add('help');
  FBuiltinCommands.Add('h');
  FBuiltinCommands.Add('history');
  FBuiltinCommands.Add('exit');
  FBuiltinCommands.Add('quit');
  FBuiltinCommands.Add('set');
  FBuiltinCommands.Add('get');
  FBuiltinCommands.Add('remove');
  FBuiltinCommands.Add('systemprompt');
  FBuiltinCommands.Add('config');
  FBuiltinCommands.Add('settings');
  FBuiltinCommands.Add('models');
  FBuiltinCommands.Add('term');
  FBuiltinCommands.Add('ollama');
  FBuiltinCommands.Add('skill');
  FBuiltinCommands.Add('skills');
  FBuiltinCommands.Add('version');
  FOllamaOpDone := True;
  FOllamaOpKind := oekNone;
  FOllamaOpError := '';
  FOllamaWaitModel := '';
  FOllamaPullPct := -1;
  FOllamaPullLastStep := -1;
  FHistory := TStringList.Create;
  FHistoryMax := 1000;
  {$IFDEF WINDOWS}
  FShellExec := 'cmd.exe';
  {$ELSE}
  FShellExec := '/bin/bash';
  {$ENDIF}
  FCommandTimeout := 0;
  FEscDelay := 1000;
  FEscPending := False;
  FEscTick := 0;
  FExitEscPending := False;
  FExitEscTick := 0;
  FAskUserInput := False;
  FAskUserCancelled := False;
  FUsePrefixes := True;
  FSearchPath := True;
  FShellHistory := TAgentShellHistory.Create;
  FShellLog := TStringList.Create;
  FCapturing := False;
  FCaptureCommand := '';
  FCaptureOutput := '';
  FCaptureError := False;
  FStartupMessage := '';
  FRunning := False;
  FLastExitCode := 0;
  FBatchMode := False;
  FAgentResult := string.Empty;
  FAgentError := string.Empty;
  CursorStyle := tcsSteadyBlock;
  // Fall back to the legacy Markdown parser
  FUseStreamingMarkdown := True;
  FMarkdownStreamPending := string.Empty;
  FMarkdownStreamColor := tcDefault;
  FMarkdownStreamDelimiter := string.Empty;
  FMarkdownStreamLineStart := True;
  FMarkdownStreamCodeBlock := False;
  FMarkdownStreamFenceChar := #0;
  FMarkdownStreamQuoteLine := False;
  FMarkdownStreamFenceLine := False;
  FMarkdownStreamAfterLinkLabel := False;
  FMarkdownStreamPrevChar := #10;
end;

destructor TCustomTermManager.Destroy;
begin
  if FSettingsLoaded then
    SaveConfiguration;

  SetAgent(nil);
  {$IFDEF WINDOWS}
  FPendingOutput.Free;
  FThinkingLines.Free;
  {$ENDIF}
  FPendingToolResults.Free;
  FShellHistory.Free;
  FShellLog.Free;
  FColors.Free;
  FHistory.Free;
  FBuiltinCommands.Free;
  FLanguages.Free;
  inherited Destroy;
end;

procedure TCustomTermManager.UpdateConsoleTitle;
var
  Title: string;
begin
  if csDesigning in ComponentState then
    Exit;

  Title := FAppName + ' - ' + Trim(GetPromptText);

  // Remove the trailing prompt marker from the window title
  if (Title <> string.Empty) and (Title[Length(Title)] = '>') then
    Delete(Title, Length(Title), 1);

  {$IFDEF WINDOWS}
  SetConsoleTitleW(pwidechar(UTF8Decode(Title)));
  {$ELSE}
  Write(#27']0;' + UTF8Encode(Title) + #7);
  Flush(Output);
  {$ENDIF}
end;

procedure TCustomTermManager.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  // Clear references when the agent is being destroyed
  if (Operation = opRemove) and (AComponent = FAgent) then
  begin
    FAgent := nil;
    FPrevAgentOnChunk := nil;
    FPrevAgentOnThinking := nil;
    FPrevAgentOnToolCall := nil;
    FPrevAgentOnToolResult := nil;
    FPrevAgentOnFinish := nil;
    FPrevAgentOnAskUser := nil;
    FPrevAgentOnSuggestInput := nil;
    FPrevAgentOnContextUsage := nil;
    FPrevAgentOnLog := nil;
    FInThinking := False;
  end;
end;

procedure TCustomTermManager.ProcessMarkdownStream(const AText: string; AFinal: boolean);
const
  MARKERS: array[0..4] of string = ('***', '**', '__', '~~', '==');
var
  S, OutputBuffer, OutputDelimiter, PendingDelimiter: string;
  P, Q, RunLength, LinkEnd, LinkDepth: SizeInt;
  OutputColor, BaseColor, InlineColor: TTermColor;
  OutputPending, OpeningBoundary, PrefixReady: boolean;
  FenceChar: char;
  MarkerIndex: integer;

  procedure FlushOutput;
  begin
    if OutputBuffer = string.Empty then
      Exit;

    SetColor(OutputColor);
    WriteText(OutputBuffer, False);
    OutputBuffer := string.Empty;
    OutputPending := False;
  end;

  procedure Emit(const AText: string; AColor: TTermColor);
  begin
    if AText = string.Empty then
      Exit;

    if OutputPending and (OutputColor <> AColor) then
      FlushOutput;

    if not OutputPending then
    begin
      OutputColor := AColor;
      OutputPending := True;
    end;

    OutputBuffer := OutputBuffer + AText;
  end;

  procedure EmitChar(AChar: char; AColor: TTermColor);
  begin
    Emit(AChar, AColor);
  end;

  function IsMarkdownEscapable(AChar: char): boolean;
  begin
    Result := AChar in ['\', '`', '*', '_', '~', '='];
  end;

  function IsPartialMarkerAt(const AText, AMarker: string; APos: SizeInt): boolean;
  var
    Remaining: SizeInt;
  begin
    Remaining := Length(AText) - APos + 1;

    Result := (Remaining > 0) and (Remaining < Length(AMarker)) and (Copy(AMarker, 1, Remaining) = Copy(AText, APos, Remaining));
  end;

  function IsWhitespace(AChar: char): boolean;
  begin
    Result := AChar in [' ', #9, #10, #13];
  end;

  function IsOpeningBoundary: boolean;
  begin
    //jcf:format=off
    if P > 1 then
      Result := IsWhitespace(S[P - 1]) or (S[P - 1] in ['.', ',', ':', ';', '!', '?', '(', ')', '[', ']', '{', '}'])
    else
      Result := IsWhitespace(FMarkdownStreamPrevChar) or (FMarkdownStreamPrevChar in
        ['.', ',', ':', ';', '!', '?', '(', ')', '[', ']', '{', '}']);
    //jcf:format=on
  end;

  function GetInlineColor(const ADelimiter: string; ADefault: TTermColor): TTermColor;
  begin
    case ADelimiter of
      '***', '**', '__':
        Result := tcMarkdownBold;
      '~~':
        Result := tcMarkdownStrike;
      '==':
        Result := tcMarkdownHighlight;
      '*', '_':
        Result := tcMarkdownItalic;
      else
        Result := ADefault;
    end;
  end;

  function TryLinePrefix(var APos: SizeInt): boolean;
  var
    I, J, Count: SizeInt;
    C: char;
  begin
    Result := True;

    if not FMarkdownStreamLineStart then
      Exit;

    I := APos;

    while (I <= Length(S)) and (S[I] = ' ') do
      Inc(I);

    if I > Length(S) then
    begin
      if not AFinal then
        Exit(False);

      Emit(Copy(S, APos, I - APos), tcDefault);
      APos := I;
      FMarkdownStreamLineStart := False;
      Exit;
    end;

    C := S[I];

    // Detect fenced code blocks before other line prefixes
    if C in ['`', '~'] then
    begin
      Count := 0;

      while (I + Count <= Length(S)) and (S[I + Count] = C) do
        Inc(Count);

      if (Count < 3) and (I + Count > Length(S)) and not AFinal then
        Exit(False);

      if Count >= 3 then
      begin
        FenceChar := C;

        if not FMarkdownStreamCodeBlock or (FMarkdownStreamFenceChar = FenceChar) then
        begin
          if not FMarkdownStreamCodeBlock then
          begin
            FMarkdownStreamCodeBlock := True;
            FMarkdownStreamFenceChar := FenceChar;
          end
          else
          begin
            FMarkdownStreamCodeBlock := False;
            FMarkdownStreamFenceChar := #0;
          end;

          Emit(Copy(S, APos, I - APos), tcDefault);
          Emit(Copy(S, I, 3), tcMarkdownMarker);

          APos := I + 3;
          FMarkdownStreamLineStart := False;
          FMarkdownStreamFenceLine := True;
          FMarkdownStreamDelimiter := string.Empty;
          FMarkdownStreamColor := tcDefault;
          FMarkdownStreamAfterLinkLabel := False;
          Exit;
        end;
      end;
    end;

    // A fenced code block treats all non-fence lines as code
    if FMarkdownStreamCodeBlock then
    begin
      Emit(Copy(S, APos, I - APos), tcMarkdownFencedCode);
      APos := I;
      FMarkdownStreamLineStart := False;
      Exit;
    end;

    // Detect headings
    if C = '#' then
    begin
      J := I;

      while (J <= Length(S)) and (S[J] = '#') do
        Inc(J);

      if J > Length(S) then
      begin
        if not AFinal then
          Exit(False);
      end
      else if (S[J] = ' ') and (J - I <= 6) then
      begin
        Emit(Copy(S, APos, I - APos), tcDefault);
        Emit(Copy(S, I, J - I), tcMarkdownMarker);

        APos := J + 1;
        FMarkdownStreamColor := tcMarkdownHeading;
        FMarkdownStreamLineStart := False;
        Exit;
      end;
    end;

    // Detect blockquotes
    if C = '>' then
    begin
      if (I = Length(S)) and not AFinal then
        Exit(False);

      Emit(Copy(S, APos, I - APos), tcDefault);
      Emit('>', tcMarkdownMarker);

      APos := I + 1;

      if (APos <= Length(S)) and (S[APos] = ' ') then
        Inc(APos);

      FMarkdownStreamColor := tcMarkdownQuote;
      FMarkdownStreamQuoteLine := True;
      FMarkdownStreamLineStart := False;
      Exit;
    end;

    // Detect unordered lists
    if C in ['-', '+', '*'] then
    begin
      if (I = Length(S)) and not AFinal then
        Exit(False);

      if (I < Length(S)) and (S[I + 1] = ' ') then
      begin
        Emit(Copy(S, APos, I - APos), tcDefault);
        Emit(C, tcMarkdownMarker);

        APos := I + 2;
        FMarkdownStreamLineStart := False;
        Exit;
      end;
    end;

    // Detect ordered lists, including nested numbering
    if C in ['0'..'9'] then
    begin
      J := I;

      while (J <= Length(S)) and (S[J] in ['0'..'9', '.']) do
        Inc(J);

      if J > Length(S) then
      begin
        if not AFinal then
          Exit(False);
      end
      else if (J > I) and (S[J - 1] = '.') then
      begin
        Emit(Copy(S, APos, I - APos), tcDefault);
        Emit(Copy(S, I, J - I), tcMarkdownMarker);

        APos := J;

        if (APos <= Length(S)) and (S[APos] = ' ') then
          Inc(APos);

        FMarkdownStreamLineStart := False;
        Exit;
      end;
    end;

    // No block prefix was found
    FMarkdownStreamLineStart := False;
  end;

begin
  if AText <> string.Empty then
    FMarkdownStreamPending := FMarkdownStreamPending + AText;

  S := FMarkdownStreamPending;
  FMarkdownStreamPending := string.Empty;

  OutputBuffer := string.Empty;
  OutputColor := tcDefault;
  OutputPending := False;

  P := 1;

  while P <= Length(S) do
  begin
    // Resolve line-level Markdown prefixes before processing inline syntax
    if FMarkdownStreamLineStart then
    begin
      PrefixReady := TryLinePrefix(P);

      if not PrefixReady then
        Break;

      if P > Length(S) then
        Break;
    end;

    // Keep the remainder of a fenced delimiter line in the default color
    if FMarkdownStreamFenceLine then
    begin
      if S[P] = #13 then
      begin
        if (P = Length(S)) and not AFinal then
          Break;

        if (P < Length(S)) and (S[P + 1] = #10) then
        begin
          Emit(#13#10, tcDefault);
          Inc(P, 2);
        end
        else
        begin
          Emit(#13, tcDefault);
          Inc(P);
        end;

        FMarkdownStreamFenceLine := False;
        FMarkdownStreamLineStart := True;
        FMarkdownStreamColor := tcDefault;
      end
      else if S[P] = #10 then
      begin
        Emit(#10, tcDefault);
        Inc(P);

        FMarkdownStreamFenceLine := False;
        FMarkdownStreamLineStart := True;
        FMarkdownStreamColor := tcDefault;
      end
      else
      begin
        EmitChar(S[P], tcDefault);
        Inc(P);
      end;

      Continue;
    end;

    // Preserve fenced code content without interpreting inline markers
    if FMarkdownStreamCodeBlock then
    begin
      if S[P] = #13 then
      begin
        if (P = Length(S)) and not AFinal then
          Break;

        if (P < Length(S)) and (S[P + 1] = #10) then
        begin
          Emit(#13#10, tcMarkdownFencedCode);
          Inc(P, 2);
          FMarkdownStreamLineStart := True;
        end
        else
        begin
          Emit(#13, tcMarkdownFencedCode);
          Inc(P);
        end;

        FMarkdownStreamColor := tcDefault;
        FMarkdownStreamDelimiter := string.Empty;
        FMarkdownStreamQuoteLine := False;
        FMarkdownStreamAfterLinkLabel := False;
      end
      else if S[P] = #10 then
      begin
        Emit(#10, tcMarkdownFencedCode);
        Inc(P);

        FMarkdownStreamLineStart := True;
        FMarkdownStreamColor := tcDefault;
        FMarkdownStreamDelimiter := string.Empty;
        FMarkdownStreamQuoteLine := False;
        FMarkdownStreamAfterLinkLabel := False;
      end
      else
      begin
        EmitChar(S[P], tcMarkdownFencedCode);
        Inc(P);
      end;

      Continue;
    end;

    BaseColor := FMarkdownStreamColor;

    // Preserve CRLF as one line ending and wait for a possible LF
    if S[P] = #13 then
    begin
      if (P = Length(S)) and not AFinal then
        Break;

      if (P < Length(S)) and (S[P + 1] = #10) then
      begin
        Emit(#13#10, tcDefault);
        Inc(P, 2);
      end
      else
      begin
        Emit(#13, BaseColor);
        Inc(P);
      end;

      FMarkdownStreamLineStart := True;
      FMarkdownStreamColor := tcDefault;
      FMarkdownStreamQuoteLine := False;
      FMarkdownStreamDelimiter := string.Empty;
      FMarkdownStreamAfterLinkLabel := False;
      Continue;
    end;

    if S[P] = #10 then
    begin
      Emit(#10, tcDefault);
      Inc(P);

      FMarkdownStreamLineStart := True;
      FMarkdownStreamColor := tcDefault;
      FMarkdownStreamQuoteLine := False;
      FMarkdownStreamDelimiter := string.Empty;
      FMarkdownStreamAfterLinkLabel := False;
      Continue;
    end;

    // Preserve escaped Markdown characters literally
    if S[P] = '\' then
    begin
      if P = Length(S) then
      begin
        if not AFinal then
          Break;

        Emit('\', BaseColor);
        Inc(P);
        Continue;
      end;

      if IsMarkdownEscapable(S[P + 1]) then
      begin
        Emit(Copy(S, P, 2), BaseColor);
        Inc(P, 2);
        Continue;
      end;

      Emit('\', BaseColor);
      Inc(P);
      Continue;
    end;

    // Process a URL only when its opening parenthesis immediately follows a link label
    if FMarkdownStreamAfterLinkLabel then
    begin
      if S[P] = '(' then
      begin
        LinkDepth := 0;
        LinkEnd := P;

        while LinkEnd <= Length(S) do
        begin
          if S[LinkEnd] = '\' then
          begin
            Inc(LinkEnd, 2);
            Continue;
          end;

          if S[LinkEnd] = '(' then
            Inc(LinkDepth)
          else if S[LinkEnd] = ')' then
          begin
            Dec(LinkDepth);

            if LinkDepth = 0 then
              Break;
          end;

          Inc(LinkEnd);
        end;

        if LinkEnd > Length(S) then
        begin
          if not AFinal then
            Break;

          Emit(Copy(S, P, Length(S) - P + 1), BaseColor);
          P := Length(S) + 1;
          FMarkdownStreamAfterLinkLabel := False;
          Continue;
        end;

        Emit(Copy(S, P, LinkEnd - P + 1), tcMarkdownLinkUrl);
        P := LinkEnd + 1;
        FMarkdownStreamAfterLinkLabel := False;
        Continue;
      end;

      FMarkdownStreamAfterLinkLabel := False;
    end;

    // Highlight square-bracket text even when it is not followed by a URL
    if S[P] = '[' then
    begin
      LinkEnd := P + 1;

      while LinkEnd <= Length(S) do
      begin
        if (S[LinkEnd] = '\') and (LinkEnd < Length(S)) then
        begin
          Inc(LinkEnd, 2);
          Continue;
        end;

        if S[LinkEnd] = ']' then
          Break;

        Inc(LinkEnd);
      end;

      if LinkEnd > Length(S) then
      begin
        if not AFinal then
          Break;

        Emit('[', BaseColor);
        Inc(P);
        Continue;
      end;

      Emit(Copy(S, P, LinkEnd - P + 1), tcMarkdownLinkText);
      P := LinkEnd + 1;
      FMarkdownStreamAfterLinkLabel := True;
      Continue;
    end;

    // Inline code has priority over other Markdown delimiters
    if S[P] = '`' then
    begin
      RunLength := 1;

      while (P + RunLength <= Length(S)) and (S[P + RunLength] = '`') do
        Inc(RunLength);

      if (P + RunLength > Length(S)) and not AFinal then
        Break;

      OutputDelimiter := Copy(S, P, RunLength);

      if FMarkdownStreamDelimiter = string.Empty then
      begin
        FMarkdownStreamDelimiter := OutputDelimiter;
        Emit(OutputDelimiter, tcMarkdownMarker);
      end
      else if (FMarkdownStreamDelimiter[1] = '`') and (FMarkdownStreamDelimiter = OutputDelimiter) then
      begin
        Emit(OutputDelimiter, tcMarkdownMarker);
        FMarkdownStreamDelimiter := string.Empty;
      end
      else if FMarkdownStreamDelimiter[1] = '`' then
        Emit(OutputDelimiter, tcMarkdownCode)
      else
        Emit(OutputDelimiter, GetInlineColor(FMarkdownStreamDelimiter, BaseColor));

      Inc(P, RunLength);
      Continue;
    end;

    // An active inline code or formatting delimiter owns the text
    if FMarkdownStreamDelimiter <> string.Empty then
    begin
      if FMarkdownStreamDelimiter[1] = '`' then
      begin
        EmitChar(S[P], tcMarkdownCode);
        Inc(P);
        Continue;
      end;

      if IsPartialMarkerAt(S, FMarkdownStreamDelimiter, P) and not AFinal then
        Break;

      if Copy(S, P, Length(FMarkdownStreamDelimiter)) = FMarkdownStreamDelimiter then
      begin
        Q := P + Length(FMarkdownStreamDelimiter);

        // Wait for the next chunk to determine the closing boundary
        if (Q > Length(S)) and not AFinal then
          Break;

        if (Q > Length(S)) or IsWhitespace(S[Q]) or (S[Q] in ['.', ',', ':', ';', '!', '?', ')', ']', '}']) then
        begin
          Emit(FMarkdownStreamDelimiter, tcMarkdownMarker);
          Inc(P, Length(FMarkdownStreamDelimiter));
          FMarkdownStreamDelimiter := string.Empty;
          Continue;
        end;

        // Treat a delimiter without a trailing boundary as regular text
        InlineColor := GetInlineColor(FMarkdownStreamDelimiter, BaseColor);
        Emit(FMarkdownStreamDelimiter, InlineColor);
        Inc(P, Length(FMarkdownStreamDelimiter));
        Continue;
      end;

      InlineColor := GetInlineColor(FMarkdownStreamDelimiter, BaseColor);
      EmitChar(S[P], InlineColor);
      Inc(P);
      Continue;
    end;

    // Prefer two-character delimiters over single-character formatting
    MarkerIndex := -1;
    OutputDelimiter := string.Empty;
    OpeningBoundary := IsOpeningBoundary;

    if OpeningBoundary then
    begin
      for Q := Low(MARKERS) to High(MARKERS) do
      begin
        if IsPartialMarkerAt(S, MARKERS[Q], P) and not AFinal then
        begin
          MarkerIndex := -2;
          Break;
        end;

        if Copy(S, P, Length(MARKERS[Q])) = MARKERS[Q] then
        begin
          MarkerIndex := Q;
          OutputDelimiter := MARKERS[Q];
          Break;
        end;
      end;
    end;

    if MarkerIndex = -2 then
      Break;

    if MarkerIndex >= 0 then
    begin
      FMarkdownStreamDelimiter := OutputDelimiter;
      Emit(OutputDelimiter, tcMarkdownMarker);
      Inc(P, Length(OutputDelimiter));
      Continue;
    end;

    // Support single-character italic markers
    if OpeningBoundary and (S[P] in ['*', '_']) then
    begin
      if P = Length(S) then
      begin
        if not AFinal then
          Break;
      end
      else if S[P + 1] = S[P] then
      begin
        FMarkdownStreamDelimiter := S[P] + S[P];
        Emit(FMarkdownStreamDelimiter, tcMarkdownMarker);
        Inc(P, 2);
        Continue;
      end;

      FMarkdownStreamDelimiter := S[P];
      Emit(S[P], tcMarkdownMarker);
      Inc(P);
      Continue;
    end;

    // Output regular text using the current block color
    EmitChar(S[P], BaseColor);
    Inc(P);
  end;

  if P > 1 then
    FMarkdownStreamPrevChar := S[P - 1];

  if AFinal then
    FMarkdownStreamPrevChar := #10;

  // Keep unprocessed characters for the next streamed chunk
  if P <= Length(S) then
    FMarkdownStreamPending := Copy(S, P, Length(S) - P + 1);

  if AFinal then
  begin
    // Emit any remaining incomplete syntax using its current text color
    if FMarkdownStreamPending <> string.Empty then
    begin
      PendingDelimiter := FMarkdownStreamDelimiter;

      if (PendingDelimiter <> string.Empty) and (PendingDelimiter[1] <> '`') then
        InlineColor := GetInlineColor(PendingDelimiter, FMarkdownStreamColor)
      else if (PendingDelimiter <> string.Empty) and (PendingDelimiter[1] = '`') then
        InlineColor := tcMarkdownCode
      else
        InlineColor := FMarkdownStreamColor;

      Emit(FMarkdownStreamPending, InlineColor);
      FMarkdownStreamPending := string.Empty;
    end;

    FMarkdownStreamDelimiter := string.Empty;
    FMarkdownStreamLineStart := True;
    FMarkdownStreamCodeBlock := False;
    FMarkdownStreamFenceLine := False;
    FMarkdownStreamFenceChar := #0;
    FMarkdownStreamColor := tcDefault;
    FMarkdownStreamQuoteLine := False;
    FMarkdownStreamAfterLinkLabel := False;
  end;

  FlushOutput;
  SetColor(tcDefault);
end;

function TCustomTermManager.SwitchActiveChat(ADelta: integer; AAllowArchived: boolean): boolean;
begin
  Result := False;
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    Exit;

  if not FAgent.SwitchChat(ADelta, AAllowArchived) then
    Exit;

  // Keep terminal directory in sync with the active chat working directory
  if Assigned(FAgent.ActiveChat) and (FAgent.ActiveChat.WorkingDirectory <> '') and
    DirectoryExists(FAgent.ActiveChat.WorkingDirectory) then
    Path := FAgent.ActiveChat.WorkingDirectory;

  RestoreActiveChat;
  ShowWelcomeBanner;
  Result := True;
end;

function TCustomTermManager.SwitchActiveProject(ADelta: integer): boolean;
begin
  Result := False;
  if not Assigned(FAgent) then
    Exit;

  if not FAgent.SwitchProject(ADelta) then
    Exit;

  RestoreActiveChat;
  ShowWelcomeBanner;
  UpdateConsoleTitle;
  Result := True;
end;

procedure TCustomTermManager.ShowWelcomeBanner;
var
  SuppressOutput: boolean;
begin
  if (FWelcome = string.Empty) or (Assigned(FAgent) and Assigned(FAgent.ActiveChat) and not FAgent.ActiveChat.IsEmpty) then
    Exit;

  // Keep welcome output out of the saved chat transcript
  SuppressOutput := FSuppressChatOutput;
  FSuppressChatOutput := True;
  try
    SetColor(tcWelcome);
    ProcessMarkdownChunk(FWelcome, True, tcWelcome);
    WriteLine(string.Empty);
    SetColor(tcDefault);
  finally
    FSuppressChatOutput := SuppressOutput;
  end;
end;

function TCustomTermManager.MoveActiveChat(ADelta: integer): boolean;
begin
  Result := False;
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    Exit;

  Result := FAgent.MoveActiveChat(ADelta);

  if Result then
    UpdateConsoleTitle;
end;

procedure TCustomTermManager.AppendChatOutput(const AText: string);
begin
  if AText = string.Empty then
    Exit;
  if FRestoringChat or FSuppressChatOutput then
    Exit;
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    Exit;

  FAgent.ActiveChat.MarkSessionActive;
  FAgent.ActiveChat.TerminalOutput :=
    FAgent.ActiveChat.TerminalOutput + AText;
end;

procedure TCustomTermManager.TrackOutputState(const AText: string);
var
  I: integer;
begin
  for I := 1 to Length(AText) do
  begin
    if AText[I] in [#10, #13] then
    begin
      if not ((AText[I] = #10) and FPreviousCharWasCR) then
      begin
        FLastLineWasBlank := not FCurrentLineHasText;
        FCurrentLineHasText := False;
      end;
      FPreviousCharWasCR := AText[I] = #13;
    end
    else
    begin
      FCurrentLineHasText := True;
      FPreviousCharWasCR := False;
    end;
  end;

  if AText <> string.Empty then
    FLastCharWasNewLine := AText[Length(AText)] in [#10, #13];
end;

procedure TCustomTermManager.SetLanguages(const AValue: TStringList);
var
  I: integer;
begin
  if not Assigned(AValue) then
    Exit;

  FLanguages.Assign(AValue);

  // Clear the selected language if it is no longer available
  for I := 0 to FLanguages.Count - 1 do
    if SameText(FLanguages.Names[I], FLanguage) then
      Exit;

  if FLanguage <> string.Empty then
  begin
    FLanguage := string.Empty;

    if Assigned(FOnLanguageChanged) then
      FOnLanguageChanged(Self, FLanguage);
  end;
end;

procedure TCustomTermManager.SetLanguage(const AValue: string);
var
  I: integer;
  NewLanguage: string;
  Found: boolean;
begin
  NewLanguage := LowerCase(Trim(AValue));

  if Length(NewLanguage) <> 2 then
    Exit;

  // Accept only languages registered in the component
  Found := False;

  for I := 0 to FLanguages.Count - 1 do
    if SameText(FLanguages.Names[I], NewLanguage) then
    begin
      NewLanguage := LowerCase(FLanguages.Names[I]);
      Found := True;
      Break;
    end;

  if not Found then
    Exit;

  if SameText(FLanguage, NewLanguage) then
    Exit;

  FLanguage := NewLanguage;

  if Assigned(FOnLanguageChanged) then
    FOnLanguageChanged(Self, FLanguage);

  DoSettingsChanged;
end;

procedure TCustomTermManager.SetPath(const AValue: string);
var
  NewPath: string;
begin
  if AValue = '' then
  begin
    FPath := '';
    UpdateConsoleTitle;

    // Keep agent workspace in sync with terminal directory
    if Assigned(FAgent) and not (csDesigning in ComponentState) then
      FAgent.RootPath := GetEffectivePath;
    Exit;
  end;
  NewPath := ExpandFileName(AValue);
  if DirectoryExists(NewPath) then
  begin
    NewPath := ExcludeTrailingPathDelimiter(NewPath);
    {$IFDEF WINDOWS}
    if (Length(NewPath) = 2) and (NewPath[2] = ':') then
      NewPath := NewPath + PathDelim;
  {$ENDIF}
    FPath := NewPath;
    UpdateConsoleTitle;

    // Keep agent workspace in sync with terminal directory
    if Assigned(FAgent) and not (csDesigning in ComponentState) then
      FAgent.RootPath := GetEffectivePath;
  end;
end;

procedure TCustomTermManager.SetAgent(const AValue: TCustomOllamaAgent);
begin
  if FAgent = AValue then
    Exit;

  // Preserve the current chat buffers before detaching the agent
  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
  begin
    FAgent.ActiveChat.TerminalHistory.Assign(FHistory);
    FAgent.ActiveChat.ShellLog.Assign(FShellLog);
  end;

  if Assigned(FAgent) then
    FAgent.RemoveFreeNotification(Self);

  FAgent := AValue;
  FPrevAgentOnChunk := nil;
  FPrevAgentOnThinking := nil;
  FPrevAgentOnToolCall := nil;
  FPrevAgentOnToolResult := nil;
  FPrevAgentOnFinish := nil;
  FPrevAgentOnAskUser := nil;
  FPrevAgentOnSuggestInput := nil;
  FPrevAgentOnLog := nil;
  FInThinking := False;

  if Assigned(FAgent) then
  begin
    FAgent.FreeNotification(Self);
    FAgent.ExecShellInfo := FShellExec;

    if Assigned(FAgent.ActiveChat) then
    begin
      FHistory.Assign(FAgent.ActiveChat.TerminalHistory);
      RestoreTerminalHistory;
      FShellLog.Assign(FAgent.ActiveChat.ShellLog);
    end;

    // Share terminal directory with the agent at runtime only
    if not (csDesigning in ComponentState) then
    begin
      FAgent.RootPath := GetEffectivePath;
      // Route agent log lines through the terminal so they are colored
      if TMethod(FAgent.OnLog).Code <> TMethod(@HandleAgentLog).Code then
        FPrevAgentOnLog := FAgent.OnLog;
      FAgent.OnLog := @HandleAgentLog;
    end;
  end;
end;

procedure TCustomTermManager.SetShellExec(const AValue: string);
begin
  if AValue = string.Empty then
    Exit;

  FShellExec := AValue;

  if Assigned(FAgent) then
    FAgent.ExecShellInfo := FShellExec;
end;

procedure TCustomTermManager.SetHistory(const AValue: TStringList);
begin
  if not Assigned(AValue) or (AValue = FHistory) then
  begin
    // Assigning nil clears the buffer, self-assignment is a no-op
    if not Assigned(AValue) then
      FHistory.Clear;
    Exit;
  end;
  FHistory.Assign(AValue);
end;

procedure TCustomTermManager.SetColors(const AValue: TTermColorScheme);
begin
  if Assigned(AValue) and (AValue <> FColors) then
    FColors.Assign(AValue);
end;

procedure TCustomTermManager.SetShellHistory(const AValue: TAgentShellHistory);
begin
  if Assigned(AValue) and (AValue <> FShellHistory) then
    FShellHistory.Assign(AValue);
end;

procedure TCustomTermManager.SetKeepScrollPosition(AValue: boolean);
begin
  if FKeepScrollPosition = AValue then
    Exit;

  FKeepScrollPosition := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetEscDelay(AValue: integer);
begin
  if FEscDelay = AValue then
    Exit;

  FEscDelay := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetShowThinking(AValue: boolean);
begin
  if FShowThinking = AValue then
    Exit;

  FShowThinking := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetShowAgentStats(AValue: boolean);
begin
  if FShowAgentStats = AValue then
    Exit;

  FShowAgentStats := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetShowToolOutput(AValue: boolean);
begin
  if FShowToolOutput = AValue then
    Exit;

  FShowToolOutput := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetShowToolRead(AValue: boolean);
begin
  if FShowToolRead = AValue then
    Exit;

  FShowToolRead := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetShowToolWrite(AValue: boolean);
begin
  if FShowToolWrite = AValue then
    Exit;

  FShowToolWrite := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetPreviewReadLimit(AValue: integer);
begin
  if FPreviewReadLimit = AValue then
    Exit;

  FPreviewReadLimit := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetCommandTimeout(AValue: integer);
begin
  if FCommandTimeout = AValue then
    Exit;

  FCommandTimeout := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetAgentStatsFormat(const AValue: string);
begin
  if FAgentStatsFormat = AValue then
    Exit;

  FAgentStatsFormat := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetPrompt(const AValue: string);
begin
  if FPrompt = AValue then
    Exit;

  FPrompt := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetThinkingLabel(const AValue: TCaption);
begin
  if FThinkingLabel = AValue then
    Exit;

  FThinkingLabel := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.SetToolCall(const AValue: string);
begin
  if FToolCall = AValue then
    Exit;

  FToolCall := AValue;
  DoSettingsChanged;
end;

procedure TCustomTermManager.ProcessMarkdownChunk(const AText: string; AFinal: boolean = False; ABaseColor: TTermColor = tcDefault);
var
  P: SizeInt;
  Line: string;
begin
  FMarkdownPending := FMarkdownPending + AText;

  while True do
  begin
    P := Pos(#10, FMarkdownPending);
    if P = 0 then
      Break;

    Line := Copy(FMarkdownPending, 1, P);
    Delete(FMarkdownPending, 1, P);
    ProcessMarkdownLine(Line, ABaseColor);
  end;

  if AFinal and (FMarkdownPending <> string.Empty) then
  begin
    ProcessMarkdownLine(FMarkdownPending);
    FMarkdownPending := string.Empty;
  end;
end;

procedure TCustomTermManager.ProcessMarkdownLine(const ALine: string; ABaseColor: TTermColor = tcDefault);
const
  MARKERS: array[0..4] of string = ('**', '__', '~~', '==', '*');
  MARKER_COLORS: array[0..4] of TTermColor = (
    tcMarkdownBold, tcMarkdownBold, tcMarkdownStrike,
    tcMarkdownHighlight, tcMarkdownItalic);
var
  Line, LineEndingText, Content: string;
  I, J, PrefixStart, ContentStart: SizeInt;
  FenceChar: char;
  BaseColor: TTermColor;

  procedure OutputText(const AText: string; AColor: TTermColor);
  begin
    if AText = string.Empty then
      Exit;

    SetColor(AColor);
    WriteText(AText, False);
  end;

  function IsEscapedAt(const AText: string; APos: SizeInt): boolean;
  var
    P, Count: SizeInt;
  begin
    Count := 0;
    P := APos - 1;

    while (P > 0) and (AText[P] = '\') do
    begin
      Inc(Count);
      Dec(P);
    end;

    Result := (Count mod 2) = 1;
  end;

  function IsMarkdownEscapable(AChar: char): boolean;
  begin
    Result := AChar in ['\', '`', '*', '_', '~', '='];
  end;

  function FindClosingCodeMarker(const AText: string; AStart, ALength: SizeInt): SizeInt;
  var
    P, RunLength: SizeInt;
  begin
    Result := 0;
    P := AStart;

    while P <= Length(AText) do
    begin
      if AText[P] = '`' then
      begin
        RunLength := 1;
        while (P + RunLength <= Length(AText)) and (AText[P + RunLength] = '`') do
          Inc(RunLength);

        if (RunLength = ALength) and not IsEscapedAt(AText, P) then
        begin
          Result := P;
          Exit;
        end;

        Inc(P, RunLength);
      end
      else
        Inc(P);
    end;
  end;

  function FindClosingMarker(const AText, AMarker: string; AStart: SizeInt): SizeInt;
  var
    P, RunLength, CodeClose: SizeInt;
  begin
    Result := 0;
    P := AStart;

    while P <= Length(AText) - Length(AMarker) + 1 do
    begin
      // Skip escaped Markdown characters
      if (AText[P] = '\') and (P < Length(AText)) and IsMarkdownEscapable(AText[P + 1]) then
      begin
        Inc(P, 2);
        Continue;
      end;

      // Inline code has priority over other Markdown delimiters
      if AText[P] = '`' then
      begin
        RunLength := 1;
        while (P + RunLength <= Length(AText)) and (AText[P + RunLength] = '`') do
          Inc(RunLength);

        CodeClose := FindClosingCodeMarker(AText, P + RunLength, RunLength);

        if CodeClose = 0 then
          Exit;

        P := CodeClose + RunLength;
        Continue;
      end;

      if (Copy(AText, P, Length(AMarker)) = AMarker) and not IsEscapedAt(AText, P) then
      begin
        Result := P;
        Exit;
      end;

      Inc(P);
    end;
  end;

  procedure ProcessInlineText(const AText: string; AColor: TTermColor);
  var
    P, Q, RunLength, CodeClose, MarkerPos, LocalMarkerIndex: SizeInt;
    CurrentDelimiter: string;
  begin
    P := 1;

    while P <= Length(AText) do
    begin
      // Preserve escaped Markdown characters as plain text
      if (AText[P] = '\') and (P < Length(AText)) and IsMarkdownEscapable(AText[P + 1]) then
      begin
        OutputText(Copy(AText, P, 2), AColor);
        Inc(P, 2);
        Continue;
      end;

      // Process inline code before all other Markdown markers
      if AText[P] = '`' then
      begin
        RunLength := 1;
        while (P + RunLength <= Length(AText)) and (AText[P + RunLength] = '`') do
          Inc(RunLength);

        CodeClose := FindClosingCodeMarker(AText, P + RunLength, RunLength);

        if CodeClose > 0 then
        begin
          OutputText(Copy(AText, P, RunLength), tcMarkdownMarker);
          OutputText(Copy(AText, P + RunLength, CodeClose - P - RunLength), tcMarkdownCode);
          OutputText(Copy(AText, CodeClose, RunLength), tcMarkdownMarker);
          P := CodeClose + RunLength;
          Continue;
        end;

        OutputText(Copy(AText, P, RunLength), AColor);
        Inc(P, RunLength);
        Continue;
      end;

      LocalMarkerIndex := -1;
      CurrentDelimiter := string.Empty;

      for Q := Low(MARKERS) to High(MARKERS) do
      begin
        if (Copy(AText, P, Length(MARKERS[Q])) = MARKERS[Q]) and not IsEscapedAt(AText, P) then
        begin
          LocalMarkerIndex := Q;
          CurrentDelimiter := MARKERS[Q];
          Break;
        end;
      end;

      if LocalMarkerIndex >= 0 then
      begin
        MarkerPos := FindClosingMarker(AText, CurrentDelimiter, P + Length(CurrentDelimiter));

        if MarkerPos > 0 then
        begin
          OutputText(CurrentDelimiter, tcMarkdownMarker);
          Content := Copy(AText, P + Length(CurrentDelimiter), MarkerPos - P - Length(CurrentDelimiter));
          OutputText(Content, MARKER_COLORS[LocalMarkerIndex]);
          OutputText(CurrentDelimiter, tcMarkdownMarker);

          P := MarkerPos + Length(CurrentDelimiter);
          Continue;
        end;
      end;

      // Output regular text until the next possible Markdown marker
      Q := P + 1;
      while Q <= Length(AText) do
      begin
        if (AText[Q] = '`') or ((AText[Q] = '\') and (Q < Length(AText)) and IsMarkdownEscapable(AText[Q + 1])) or
          ((Copy(AText, Q, 2) = '**') or (Copy(AText, Q, 2) = '__') or (Copy(AText, Q, 2) = '~~') or
          (Copy(AText, Q, 2) = '==')) or (AText[Q] = '*') then
          Break;

        Inc(Q);
      end;

      OutputText(Copy(AText, P, Q - P), AColor);
      P := Q;
    end;
  end;

begin
  Line := ALine;
  LineEndingText := string.Empty;

  // Keep the original line ending unchanged
  if (Length(Line) > 0) and (Line[Length(Line)] = #10) then
  begin
    LineEndingText := #10;
    Delete(Line, Length(Line), 1);

    if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
    begin
      LineEndingText := #13#10;
      Delete(Line, Length(Line), 1);
    end;
  end;

  // Detect fenced code blocks
  I := 1;
  while (I <= Length(Line)) and (Line[I] = ' ') do
    Inc(I);

  if (I <= Length(Line) - 2) and ((Copy(Line, I, 3) = '```') or (Copy(Line, I, 3) = '~~~')) then
  begin
    FenceChar := Line[I];

    if not FMarkdownFencedCode then
    begin
      FMarkdownFencedCode := True;
      FMarkdownFenceChar := FenceChar;
    end
    else if FMarkdownFenceChar = FenceChar then
      FMarkdownFencedCode := False;

    OutputText(Copy(Line, 1, I - 1), tcDefault);
    OutputText(Copy(Line, I, 3), tcMarkdownMarker);
    OutputText(Copy(Line, I + 3, MaxInt), tcDefault);
    OutputText(LineEndingText, tcDefault);
    SetColor(tcDefault);
    Exit;
  end;

  if FMarkdownFencedCode then
  begin
    OutputText(Line + LineEndingText, tcMarkdownFencedCode);
    SetColor(tcDefault);
    Exit;
  end;

  // Detect Markdown line prefixes
  PrefixStart := 1;
  while (PrefixStart <= Length(Line)) and (Line[PrefixStart] = ' ') do
    Inc(PrefixStart);

  ContentStart := PrefixStart;
  BaseColor := ABaseColor;

  // Detect headings
  J := PrefixStart;
  while (J <= Length(Line)) and (Line[J] = '#') do
    Inc(J);

  if (J > PrefixStart) and (J <= Length(Line)) and (Line[J] = ' ') and (J - PrefixStart <= 6) then
  begin
    BaseColor := tcMarkdownHeading;

    OutputText(Copy(Line, 1, PrefixStart - 1), tcDefault);
    OutputText(Copy(Line, PrefixStart, J - PrefixStart), tcMarkdownMarker);
    ContentStart := J + 1;
  end
  else if (PrefixStart <= Length(Line)) and (Line[PrefixStart] = '>') then
  begin
    BaseColor := tcMarkdownQuote;

    OutputText(Copy(Line, 1, PrefixStart - 1), tcDefault);
    OutputText('>', tcMarkdownMarker);
    ContentStart := PrefixStart + 1;

    if (ContentStart <= Length(Line)) and (Line[ContentStart] = ' ') then
      Inc(ContentStart);
  end
  else
  begin
    // Detect unordered lists
    if (PrefixStart <= Length(Line)) and (Line[PrefixStart] in ['-', '+', '*']) and (PrefixStart < Length(Line)) and
      (Line[PrefixStart + 1] = ' ') then
    begin
      OutputText(Copy(Line, 1, PrefixStart - 1), tcDefault);
      OutputText(Line[PrefixStart], tcMarkdownMarker);
      ContentStart := PrefixStart + 2;
    end
    else
    begin
      // Detect ordered lists, including nested numbering such as 1.1.
      J := PrefixStart;
      while (J <= Length(Line)) and (Line[J] in ['0'..'9', '.']) do
        Inc(J);

      if (J > PrefixStart) and (Line[J - 1] = '.') then
      begin
        OutputText(Copy(Line, 1, PrefixStart - 1), tcDefault);
        OutputText(Copy(Line, PrefixStart, J - PrefixStart), tcMarkdownMarker);
        ContentStart := J;

        if (ContentStart <= Length(Line)) and (Line[ContentStart] = ' ') then
          Inc(ContentStart);
      end;
    end;

    // Preserve indentation on regular text lines
    if ContentStart = PrefixStart then
      OutputText(Copy(Line, 1, PrefixStart - 1), tcDefault);
  end;

  // Parse the remaining text even when the line has a Markdown prefix
  ProcessInlineText(Copy(Line, ContentStart, MaxInt), BaseColor);

  OutputText(LineEndingText, tcDefault);
  SetColor(tcDefault);
end;

procedure TCustomTermManager.HandleAgentChunk(Sender: TObject; const AText: string);
begin
  FFirstChunkSeen := True;
  // Close thinking block if open, this also resets color
  CloseThinking;

  if not FAnswerBlockStarted then
  begin
    BeginOutputBlock;
    FAnswerBlockStarted := True;
  end;

  if FUseStreamingMarkdown then
    ProcessMarkdownStream(AText)
  else
    ProcessMarkdownChunk(AText);

  if Assigned(FPrevAgentOnChunk) then
    FPrevAgentOnChunk(Sender, AText);
end;

procedure TCustomTermManager.CloseThinking;
begin
  if FInThinking then
  begin
    SetColor(tcDefault);

    {$IFDEF WINDOWS}
    if not FShowThinking then
      ClearThinkingWindow
    else
  {$ENDIF}
    begin
      // Close the last thinking line if it was not terminated
      EnsureNewLine;
    end;

    FInThinking := False;
    BeginOutputBlock;
  end;
  // Always reset color, even if no thinking block was open
  SetColor(tcDefault);
end;

procedure TCustomTermManager.HandleAgentThinking(Sender: TObject; const AText: string);
begin
  FFirstChunkSeen := True;
  // Emit label and newline once at the beginning of a thinking block
  if not FInThinking then
  begin
    BeginOutputBlock;
    SetColor(tcThinkingBadge);
    WriteText(FThinkingLabel, True);
    SetColor(tcDefault);
    WriteLine('', True);
    // Switch to thinking text color for the reasoning body
    SetColor(tcDim);
    FInThinking := True;

    {$IFDEF WINDOWS}
    FThinkingLines.Clear;
    FThinkingRenderedLines := 0;
    FThinkingPreviousCR := False;
  {$ENDIF}
  end;

  if FShowThinking then
    WriteText(AText, True)
  else
  begin
    {$IFDEF WINDOWS}
    if not FBatchMode then
      UpdateThinkingWindow(AText);
  {$ENDIF}
  end;

  if Assigned(FPrevAgentOnThinking) then
    FPrevAgentOnThinking(Sender, AText);
end;

procedure TCustomTermManager.HandleAgentToolCall(Sender: TObject; const AName, AArgsJson: string; AIndex, ACount: integer);
begin
  // Any tool call means the agent has started working
  FFirstChunkSeen := True;
  CloseThinking;
  BeginOutputBlock;

  FCurrentToolName := AName;
  FCurrentToolArgsJson := AArgsJson;
  FCurrentToolTemplateLine := 0;
  FCurrentToolIndex := AIndex;
  FCurrentToolCount := ACount;
  FCurrentToolErrorShown := False;

  if AName = 'finish' then
  begin
    FFinishToolCalled := True;

    SetColor(tcToolBadge);
    if ACount > 1 then
      WriteText('[finish] (' + IntToStr(AIndex) + '/' + IntToStr(ACount) + ')', True)
    else
      WriteText('[finish]', True);
    SetColor(tcDefault);
    WriteLine('', True);

    if Assigned(FPrevAgentOnToolCall) then
      FPrevAgentOnToolCall(Sender, AName, AArgsJson, AIndex, ACount);

    FCurrentToolName := string.Empty;
    Exit;
  end;

  FCurrentToolName := AName;

  // Print the tool header and its arguments
  WriteToolHeader(AName, AArgsJson, AIndex, ACount);

  if Assigned(FPrevAgentOnToolCall) then
    FPrevAgentOnToolCall(Sender, AName, AArgsJson, AIndex, ACount);
end;

procedure TCustomTermManager.HandleAgentToolPreview(Sender: TObject; const AName, APreview: string);
var
  PreviewText: string;
  IsError: boolean;
begin
  FCurrentToolPreviewReceived := APreview <> string.Empty;
  PreviewText := string.Empty;
  IsError := Copy(APreview, 1, 2) = 'e' + #9;

  // Preserve the existing preview visibility rules
  if IsError then
  begin
    PreviewText := APreview.Preview(FPreviewReadLimit, True, True, False);
    FCurrentToolErrorShown := not FBatchMode;
  end
  else if SameText(AName, 'write_file') or SameText(AName, 'edit_file') or SameText(AName, 'insert_code') or
    SameText(AName, 'replace_range') or SameText(AName, 'apply_patch') or SameText(AName, 'delete_file') or
    SameText(AName, 'move_file') or SameText(AName, 'copy_file') or SameText(AName, 'create_directory') or
    SameText(AName, 'git_commit') then
  begin
    if FShowToolWrite then
      PreviewText := APreview;
  end
  else if SameText(AName, 'open_file') or SameText(AName, 'open_agents_md') or SameText(AName, 'list_files') or
    SameText(AName, 'glob') or SameText(AName, 'grep') or SameText(AName, 'file_info') or SameText(AName, 'git_status') or
    SameText(AName, 'git_log') or SameText(AName, 'git_diff') or SameText(AName, 'web_search') or
    SameText(AName, 'web_fetch') or SameText(AName, 'exec_command') or SameText(AName, 'skill_search') or
    SameText(AName, 'skill_fetch') or SameText(AName, 'load_skill') then
  begin
    if FShowToolRead then
      PreviewText := APreview.Preview(FPreviewReadLimit, True, True, False);
  end;

  // Resume the template only when it contains a preview placeholder
  if (FCurrentToolTemplateLine >= 0) and (FCurrentToolName = AName) then
    WriteToolHeader(AName, FCurrentToolArgsJson, FCurrentToolIndex, FCurrentToolCount,
      FCurrentToolTemplateLine, 'preview', PreviewText, IsError);

  if Assigned(FPrevAgentOnToolPreview) then
    FPrevAgentOnToolPreview(Sender, AName, APreview);
end;

procedure TCustomTermManager.HandleAgentToolResult(Sender: TObject; const AName, AResult: string);
var
  Data: TJSONData;

  function IsEmptyJsonData(AData: TJSONData): boolean;
  var
    I: integer;
    Obj: TJSONObject;
    CountData: TJSONData;
    HasResultArray: boolean;
  begin
    Result := True;

    if AData.JSONType = jtNull then
      Exit;

    if AData is TJSONObject then
    begin
      Obj := TJSONObject(AData);
      CountData := Obj.Find('count');
      HasResultArray := False;

      // Recognize result objects with an explicit zero count
      if Assigned(CountData) and (CountData.JSONType = jtNumber) then
        if CountData.AsInteger = 0 then
        begin
          for I := 0 to Obj.Count - 1 do
            if Obj.Items[I] is TJSONArray then
            begin
              HasResultArray := True;
              if TJSONArray(Obj.Items[I]).Count > 0 then
                Exit(False);
            end;

          if HasResultArray then
            Exit(True);
        end;

      for I := 0 to Obj.Count - 1 do
        if not IsEmptyJsonData(Obj.Items[I]) then
          Exit(False);
      Exit;
    end;

    if AData is TJSONArray then
    begin
      for I := 0 to TJSONArray(AData).Count - 1 do
        if not IsEmptyJsonData(TJSONArray(AData).Items[I]) then
          Exit(False);
      Exit;
    end;

    case AData.JSONType of
      jtNumber:
        Result := AData.AsFloat = 0;
      jtString:
        Result := Trim(AData.AsString) = string.Empty;
      else
        Result := False;
    end;
  end;

begin
  // Synchronize the terminal directory after an agent shell command
  if SameText(AName, 'exec_command') and Assigned(FAgent) and (FAgent.RootPath <> FPath) and DirectoryExists(FAgent.RootPath) then
    SetPath(FAgent.RootPath);

  // Show a fallback preview when the tool returned no meaningful result
  if (FCurrentToolTemplateLine >= 0) and (FCurrentToolName = AName) and not FCurrentToolPreviewReceived then
  begin
    if Trim(AResult) = string.Empty then
      WriteToolHeader(AName, FCurrentToolArgsJson, FCurrentToolIndex, FCurrentToolCount,
        FCurrentToolTemplateLine, 'preview', 'Tool returned no results.', False)
    else
    begin
      Data := nil;
      try
        Data := GetJSON(AResult);
        if IsEmptyJsonData(Data) then
          WriteToolHeader(AName, FCurrentToolArgsJson, FCurrentToolIndex, FCurrentToolCount,
            FCurrentToolTemplateLine, 'preview', 'f		Tool returned no results.', False);
      except
        ; // Keep non-JSON tool output unchanged
      end;
      Data.Free;
    end;
  end;

  // Resume the template at the result placeholder
  if (FCurrentToolTemplateLine >= 0) and (FCurrentToolName = AName) then
    WriteToolHeader(AName, FCurrentToolArgsJson, FCurrentToolIndex, FCurrentToolCount,
      FCurrentToolTemplateLine, 'result', AResult);

  // Remove the completed tool call from the pending queue
  if FPendingToolResults.Count > 0 then
    FPendingToolResults.Delete(0);

  FCurrentToolTemplateLine := -1;
  FCurrentToolArgsJson := string.Empty;
  FCurrentToolName := string.Empty;
  FCurrentToolShowResult := False;
  FCurrentToolPreviewReceived := False;

  if Assigned(FPrevAgentOnToolResult) then
    FPrevAgentOnToolResult(Sender, AName, AResult);
end;

procedure TCustomTermManager.HandleAgentPlan(Sender: TObject; const AOperation, APlanJson, ACompletedStepId: string;
  APlanCompleted: boolean);
var
  Data, StepsData, SubstepsData: TJSONData;
  PlanObj, StepObj, SubstepObj: TJSONObject;
  Steps, Substeps: TJSONArray;
  StepStatus, StepText, StepPrefix, Header: string;
  SubstepStatus, SubstepText, SubstepPrefix: string;
  PlanLabel, StepLabel, SubstepLabel: string;
  I, J, StepCount: integer;
  ActiveStepIndex, ActiveSubstepIndex, ActiveSubstepCount: integer;
  LastCompletedStepIndex, LastCompletedSubstepIndex: integer;
  CompletedStepCount, CompletedSubstepCount: integer;
  PlanFullyCompleted: boolean;
begin
  FFirstChunkSeen := True;
  CloseThinking;

  if FBatchMode then
  begin
    if Assigned(FPrevAgentOnPlan) then
      FPrevAgentOnPlan(Sender, AOperation, APlanJson, ACompletedStepId, APlanCompleted);
    Exit;
  end;

  // Select labels according to the current agent mode
  PlanLabel := 'PLAN';
  StepLabel := 'STEP';
  SubstepLabel := 'SUBSTEP';

  if Assigned(FAgent) and (FAgent.Mode = amInterview) then
  begin
    PlanLabel := 'INTERVIEW';
    StepLabel := 'QUESTION';
    SubstepLabel := 'FOLLOW-UP QUESTION';
  end;

  Data := nil;
  try
    try
      Data := GetJSON(APlanJson);
    except
      Exit;
    end;

    if not (Data is TJSONObject) then
      Exit;

    PlanObj := TJSONObject(Data);
    StepsData := PlanObj.Find('steps');

    if not (StepsData is TJSONArray) then
      Exit;

    Steps := TJSONArray(StepsData);
    StepCount := Steps.Count;
    ActiveStepIndex := 0;
    ActiveSubstepIndex := 0;
    ActiveSubstepCount := 0;
    LastCompletedStepIndex := 0;
    LastCompletedSubstepIndex := 0;
    CompletedStepCount := 0;
    CompletedSubstepCount := 0;
    PlanFullyCompleted := StepCount > 0;

    // Determine the active position and overall plan status
    for I := 0 to StepCount - 1 do
    begin
      if Steps.Items[I].JSONType <> jtObject then
      begin
        PlanFullyCompleted := False;
        Continue;
      end;

      StepObj := TJSONObject(Steps.Items[I]);
      StepStatus := StepObj.Get('status', string.Empty);

      if StepStatus = 'completed' then
      begin
        LastCompletedStepIndex := I + 1;
        Inc(CompletedStepCount);
      end
      else
        PlanFullyCompleted := False;

      if (ActiveStepIndex = 0) and (StepStatus = 'in_progress') then
      begin
        ActiveStepIndex := I + 1;
        SubstepsData := StepObj.Find('substeps');

        if SubstepsData is TJSONArray then
        begin
          Substeps := TJSONArray(SubstepsData);
          ActiveSubstepCount := Substeps.Count;
          LastCompletedSubstepIndex := 0;

          for J := 0 to Substeps.Count - 1 do
          begin
            if Substeps.Items[J].JSONType <> jtObject then
              Continue;

            SubstepObj := TJSONObject(Substeps.Items[J]);
            SubstepStatus := SubstepObj.Get('status', string.Empty);

            if SubstepStatus = 'completed' then
            begin
              LastCompletedSubstepIndex := J + 1;
              Inc(CompletedSubstepCount);
            end;

            if (ActiveSubstepIndex = 0) and (SubstepStatus = 'in_progress') then
              ActiveSubstepIndex := J + 1;
          end;
        end;
      end;
    end;

    PlanFullyCompleted := PlanFullyCompleted or APlanCompleted;

    if PlanFullyCompleted then
      Header := PlanLabel + ' COMPLETED ' + BuildProgressBar(StepCount, StepCount)
    else if ActiveStepIndex > 0 then
    begin
      Header := PlanLabel + ' ' + IntToStr(ActiveStepIndex) + '/' + IntToStr(StepCount) + ' ' +
        BuildProgressBar(CompletedStepCount, StepCount);

      if ActiveSubstepCount > 0 then
      begin
        Header := Header + ' | ' + SubstepLabel + ' ' + IntToStr(ActiveSubstepIndex) + '/' +
          IntToStr(ActiveSubstepCount) + ' ' + BuildProgressBar(CompletedSubstepCount, ActiveSubstepCount);

        if (LastCompletedSubstepIndex > 0) and (LastCompletedSubstepIndex < ActiveSubstepIndex) then
          Header := Header + ' | ' + SubstepLabel + ' ' + IntToStr(LastCompletedSubstepIndex) + ' COMPLETED'
        else if (LastCompletedStepIndex > 0) and (LastCompletedStepIndex < ActiveStepIndex) then
          Header := Header + ' | ' + StepLabel + ' ' + IntToStr(LastCompletedStepIndex) + ' COMPLETED';
      end
      else if (LastCompletedStepIndex > 0) and (LastCompletedStepIndex < ActiveStepIndex) then
        Header := Header + ' | ' + StepLabel + ' ' + IntToStr(LastCompletedStepIndex) + ' COMPLETED';
    end
    else if AOperation = 'submit_plan' then
      Header := PlanLabel + ' STARTED'
    else if AOperation = 'update_plan' then
      Header := PlanLabel + ' UPDATED'
    else
      Header := PlanLabel;

    Header := '[' + Header + ']';

    BeginOutputBlock;

    SetColor(tcPlanBadge);
    WriteText(Header, False);
    SetColor(tcDefault);
    WriteLine(string.Empty, False);

    // Display the plan goal before its steps
    StepText := Trim(PlanObj.Get('goal', string.Empty));
    if StepText <> string.Empty then
    begin
      SetColor(tcPlanText);
      WriteLine(rsTermPlanGoal + StepText, False);
      SetColor(tcDefault);
    end;

    for I := 0 to StepCount - 1 do
    begin
      if Steps.Items[I].JSONType <> jtObject then
        Continue;

      StepObj := TJSONObject(Steps.Items[I]);
      StepStatus := StepObj.Get('status', string.Empty);
      StepText := Trim(StepObj.Get('description', string.Empty));

      if StepText = string.Empty then
        StepText := Trim(StepObj.Get('title', string.Empty))
      else if Trim(StepObj.Get('title', string.Empty)) <> string.Empty then
        StepText := Trim(StepObj.Get('title', string.Empty)) + ' - ' + StepText;

      if PlanFullyCompleted or (StepStatus = 'completed') then
        SetColor(tcPlanCompleted)
      else
        SetColor(tcPlanText);

      if StepText = string.Empty then
      begin
        StepText := 'Step ' + IntToStr(I + 1);

        if PlanFullyCompleted or (StepStatus = 'completed') then
          StepPrefix := '✓ '
        else if StepStatus = 'in_progress' then
          StepPrefix := '> '
        else
          StepPrefix := string.Empty;

        WriteLine(StepPrefix + StepText, False);
      end
      else
      begin
        if PlanFullyCompleted or (StepStatus = 'completed') then
          StepPrefix := '✓ ' + LowerCase(StepLabel) + ' '
        else if StepStatus = 'in_progress' then
          StepPrefix := '> ' + LowerCase(StepLabel) + ' '
        else
          StepPrefix := LowerCase(StepLabel) + ' ';

        WriteLine(StepPrefix + IntToStr(I + 1) + ': ' + StepText, False);
      end;

      SubstepsData := StepObj.Find('substeps');

      if not (SubstepsData is TJSONArray) then
        Continue;

      Substeps := TJSONArray(SubstepsData);

      for J := 0 to Substeps.Count - 1 do
      begin
        if Substeps.Items[J].JSONType <> jtObject then
          Continue;

        SubstepObj := TJSONObject(Substeps.Items[J]);
        SubstepStatus := SubstepObj.Get('status', string.Empty);
        SubstepText := Trim(SubstepObj.Get('description', string.Empty));

        if SubstepText = string.Empty then
          SubstepText := Trim(SubstepObj.Get('title', string.Empty))
        else if Trim(SubstepObj.Get('title', string.Empty)) <> string.Empty then
          SubstepText := Trim(SubstepObj.Get('title', string.Empty)) + ' - ' + SubstepText;

        if PlanFullyCompleted or (StepStatus = 'completed') or (SubstepStatus = 'completed') then
          SetColor(tcPlanCompleted)
        else
          SetColor(tcPlanText);

        if PlanFullyCompleted or (StepStatus = 'completed') or (SubstepStatus = 'completed') then
          SubstepPrefix := '  ✓ ' + LowerCase(SubstepLabel) + ' '
        else if (SubstepStatus = 'in_progress') and not PlanFullyCompleted then
          SubstepPrefix := '  > ' + LowerCase(SubstepLabel) + ' '
        else
          SubstepPrefix := '  ' + LowerCase(SubstepLabel) + ' ';

        WriteLine(SubstepPrefix + IntToStr(I + 1) + '.' + IntToStr(J + 1) + ': ' + SubstepText, False);
      end;
    end;

    SetColor(tcDefault);
  finally
    Data.Free;
  end;

  // Refresh the native title immediately after the plan changes
  UpdateConsoleTitle;

  if Assigned(FPrevAgentOnPlan) then
    FPrevAgentOnPlan(Sender, AOperation, APlanJson, ACompletedStepId, APlanCompleted);
end;

procedure TCustomTermManager.WriteToolHeader(const AName, AArgsJson: string; AIndex, ACount: integer;
  AStartLine: integer; const APlaceholder: string; const APlaceholderText: string; APlaceholderError: boolean);
var
  VName, Category, Operation, Action, Destination: string;
  Op, NameText, TemplateLine, TemplateText, Token, TokenValue: string;
  StartLine, EndLine, LineCount: integer;
  Data: TJSONData;
  Obj: TJSONObject;
  Item, ArgData: TJSONData;
  Lines: TStringList;
  I: integer;

  function GetStringArg(const AKey: string): string;
  var
    ArgData: TJSONData;
  begin
    Result := string.Empty;
    ArgData := Obj.Find(AKey);

    if (ArgData <> nil) and (ArgData.JSONType = jtString) then
      Result := Trim(ArgData.AsString);

    if Result <> string.Empty then
      FCurrentToolPrimaryArg := LowerCase(AKey);
  end;

  function GetOperationType(const AToolName: string): string;
  begin
    Result := string.Empty;

    if SameText(AToolName, 'open_file') or SameText(AToolName, 'open_agents_md') or SameText(AToolName, 'glob') or
      SameText(AToolName, 'list_files') or SameText(AToolName, 'grep') or SameText(AToolName, 'file_info') or
      SameText(AToolName, 'git_status') or SameText(AToolName, 'git_diff') or SameText(AToolName, 'git_log') or
      SameText(AToolName, 'web_fetch') or SameText(AToolName, 'web_search') then
      Result := 'READ'
    else if SameText(AToolName, 'write_file') or SameText(AToolName, 'edit_file') or SameText(AToolName, 'delete_file') or
      SameText(AToolName, 'apply_patch') or SameText(AToolName, 'insert_code') or SameText(AToolName, 'replace_range') or
      SameText(AToolName, 'move_file') or SameText(AToolName, 'copy_file') or SameText(AToolName, 'create_directory') or
      SameText(AToolName, 'git_commit') then
      Result := 'WRITE'
    else if SameText(AToolName, 'exec_command') or SameText(AToolName, 'exec_script') then
      Result := 'EXEC';
  end;

  function BuildCompactToolArguments: string;
  var
    Key, Value: string;
    Item: TJSONData;
    I: integer;
  begin
    Result := string.Empty;

    if FShowToolOutput or not Assigned(Obj) or (Category = 'PLAN') or (Category = 'INTERVIEW') then
      Exit;

    for I := 0 to Obj.Count - 1 do
    begin
      Key := LowerCase(Obj.Names[I]);
      Item := Obj.Items[I];

      // Skip large payload fields
      if (Key = 'content') or (Key = 'patch') or (Key = 'old_string') or (Key = 'new_string') or
        (Key = 'script') or (Key = 'diff') then
        Continue;

      // Skip structured planning data in compact headers
      if (Category = 'PLAN') or (Category = 'INTERVIEW') then
        if (Key = 'plan') or (Key = 'steps') then
          Continue;

      // Skip fields already displayed in the tool header
      if (Key = FCurrentToolPrimaryArg) or (Key = 'path') or (Key = 'file') or (Key = 'filename') or
        (Key = 'command') or (Key = 'url') or ((SameText(FCurrentToolName, 'open_file')) and
        ((Key = 'start_line') or (Key = 'end_line') or (Key = 'line_count') or (Key = 'max_bytes'))) or
        (((SameText(FCurrentToolName, 'move_file')) or (SameText(FCurrentToolName, 'copy_file'))) and
        ((Key = 'source') or (Key = 'destination'))) then
        Continue;

      if Item.JSONType in [jtObject, jtArray] then
        Continue;

      if Item.JSONType = jtNull then
        Value := 'null'
      else
        Value := Item.AsString;

      if Length(Value) > 160 then
        Value := Copy(Value, 1, 160) + '...';

      if Key <> string.Empty then
        Key[1] := UpCase(Key[1]);

      Result := Result + '; ' + Key + ': ' + Value;
    end;
  end;

  procedure WriteTemplateText(const AText: string);
  var
    S: string;
    StartPos, OpenPos, ClosePos: integer;
    Color: TTermColor;
  begin
    S := AText;
    StartPos := 1;

    while StartPos <= Length(S) do
    begin
      OpenPos := Pos('{', Copy(S, StartPos, MaxInt));

      if OpenPos = 0 then
      begin
        WriteText(Copy(S, StartPos, MaxInt), True);
        Break;
      end;

      OpenPos := OpenPos + StartPos - 1;

      if OpenPos > StartPos then
        WriteText(Copy(S, StartPos, OpenPos - StartPos), True);

      ClosePos := Pos('}', Copy(S, OpenPos + 1, MaxInt));

      if ClosePos = 0 then
      begin
        WriteText(Copy(S, OpenPos, MaxInt), True);
        Break;
      end;

      ClosePos := ClosePos + OpenPos;

      Token := LowerCase(Copy(S, OpenPos + 1, ClosePos - OpenPos - 1));
      TokenValue := string.Empty;
      Color := tcDefault;

      if Token = 'op' then
      begin
        TokenValue := Op;
        if Op = 'WRITE' then
          Color := tcToolWriteOp
        else if (Op = 'READ') or (Op = 'EXEC') then
          Color := tcToolReadOp;
      end
      else if Token = 'name' then
      begin
        TokenValue := NameText;
        Color := tcToolBadge;
      end
      else if Token = 'target' then
      begin
        TokenValue := Action + BuildCompactToolArguments;
        Color := tcToolContent;
      end
      else
      begin
        ArgData := nil;
        if Assigned(Obj) then
          ArgData := Obj.Find(Token);

        if ArgData <> nil then
        begin
          // Keep planning payloads out of tool headers
          if ((Category = 'PLAN') or (Category = 'INTERVIEW')) and ((Token = 'plan') or (Token = 'steps')) then
            TokenValue := string.Empty
          else if ArgData.JSONType = jtString then
            TokenValue := ArgData.AsString
          else
            TokenValue := ArgData.AsJSON;
        end
        else
          TokenValue := Copy(S, OpenPos, ClosePos - OpenPos + 1);
      end;

      if TokenValue <> string.Empty then
      begin
        SetColor(Color);
        WriteText(TokenValue, True);
        SetColor(tcDefault);
      end;

      StartPos := ClosePos + 1;
    end;
  end;

begin
  // Reset preview spacing when a new tool batch starts
  if (AStartLine = 0) and (FPendingToolResults.Count = 0) then
    FToolPreviewCount := 0;

  VName := LowerCase(AName);
  Category := 'TOOL';
  Operation := UpperCase(AName);
  Action := string.Empty;
  Destination := string.Empty;
  Op := GetOperationType(AName);
  FCurrentToolPrimaryArg := string.Empty;
  FCurrentToolShowResult := False;

  // Detect tool category from its name
  if (Pos('file', VName) > 0) or (Pos('read', VName) > 0) or (Pos('write', VName) > 0) or (Pos('edit', VName) > 0) or
    (VName = 'glob') or (VName = 'grep') then
    Category := 'FILE'
  else if (Pos('exec', VName) > 0) or (Pos('shell', VName) > 0) or (Pos('script', VName) > 0) then
    Category := 'SHELL'
  else if Pos('git', VName) > 0 then
    Category := 'GIT'
  else if (Pos('web', VName) > 0) or (Pos('search', VName) > 0) or (Pos('fetch', VName) > 0) then
    Category := 'WEB'
  else if (VName = 'submit_plan') or (VName = 'update_plan') or (VName = 'complete_step') then
  begin
    if Assigned(FAgent) and (FAgent.Mode = amInterview) then
      Category := 'INTERVIEW'
    else
      Category := 'PLAN';
  end;

  Data := nil;
  Obj := nil;
  Lines := TStringList.Create;

  try
    try
      Data := GetJSON(AArgsJson);
    except
      Data := nil;
    end;

    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      Obj := TJSONObject(Data);

      // Select the primary action independently of JSON property order
      Action := GetStringArg('command');

      if Action = string.Empty then
        Action := GetStringArg('path');

      if Action = string.Empty then
        Action := GetStringArg('url');

      // File transfers show both source and destination
      if (Action = string.Empty) and ((VName = 'move_file') or (VName = 'copy_file')) then
      begin
        Action := GetStringArg('source');
        Destination := GetStringArg('destination');

        if (Action <> string.Empty) and (Destination <> string.Empty) then
          Action := Action + ' -> ' + Destination;
      end;

      if Action = string.Empty then
        Action := GetStringArg('pattern');

      if Action = string.Empty then
        Action := GetStringArg('question');

      if Action = string.Empty then
        Action := GetStringArg('message');

      if (Action = string.Empty) and (Category <> 'PLAN') and (Category <> 'INTERVIEW') then
        Action := GetStringArg('goal');

      if (Action = string.Empty) and (Category <> 'PLAN') and (Category <> 'INTERVIEW') then
        Action := GetStringArg('operation');

      if (Action = string.Empty) and (Category <> 'PLAN') and (Category <> 'INTERVIEW') then
        Action := GetStringArg('step_id');

      if Action = string.Empty then
        Action := GetStringArg('query');

      // Show the loaded skill and optional resource in the tool header
      if SameText(AName, 'load_skill') then
      begin
        VName := Trim(Obj.Get('name', string.Empty));
        if VName = string.Empty then
          VName := Trim(Obj.Get('id', string.Empty));

        if VName <> string.Empty then
          Action := VName;

        VName := Trim(Obj.Get('resource', string.Empty));
        if VName <> string.Empty then
        begin
          VName := StringReplace(VName, '\', '/', [rfReplaceAll]);
          I := LastDelimiter('/', VName);
          if I > 0 then
            VName := Copy(VName, I + 1, MaxInt);

          Action := Action + '; Resource: ' + VName;
        end;
      end;

      // Add the requested line range to file reading tool headers
      if SameText(AName, 'open_file') then
      begin
        if (Obj.Find('start_line') <> nil) or (Obj.Find('end_line') <> nil) or (Obj.Find('line_count') <> nil) then
        begin
          StartLine := Obj.Get('start_line', 1);
          EndLine := Obj.Get('end_line', -1);
          LineCount := Obj.Get('line_count', 0);

          if EndLine > 0 then
            Action := Action + '; Lines ' + IntToStr(StartLine) + '-' + IntToStr(EndLine)
          else if LineCount > 0 then
            Action := Action + '; Lines ' + IntToStr(StartLine) + '-' + IntToStr(StartLine + LineCount - 1)
          else
            Action := Action + '; Line ' + IntToStr(StartLine);
        end
        else if Obj.Get('max_bytes', 0) > 0 then
          Action := Action + '; Max ' + IntToStr(Obj.Get('max_bytes', 0)) + ' bytes';
      end;

      // Support user-defined tools and other tools without known primary parameters
      if (Action = string.Empty) and (Category <> 'PLAN') and (Category <> 'INTERVIEW') then
        for I := 0 to Obj.Count - 1 do
        begin
          Item := Obj.Items[I];
          VName := LowerCase(Obj.Names[I]);

          if (Item.JSONType <> jtString) or (Trim(Item.AsString) = string.Empty) then
            Continue;

          if (VName = 'content') or (VName = 'patch') or (VName = 'script') or (VName = 'diff') or
            (VName = 'old_string') or (VName = 'new_string') or (VName = 'shell') or (VName = 'query') then
            Continue;

          Action := Trim(Item.AsString);
          FCurrentToolPrimaryArg := LowerCase(Obj.Names[I]);
          Break;
        end;
    end;

    // Show the workspace root for tools operating on the entire workspace
    if Action = string.Empty then
      if SameText(AName, 'glob') or SameText(AName, 'grep') or SameText(AName, 'list_files') or
        SameText(AName, 'open_agents_md') or SameText(AName, 'git_status') or SameText(AName, 'git_diff') or
        SameText(AName, 'git_log') then
        Action := '.';

    // Keep the operation readable
    Operation := UpperCase(AName);
    if Pos('_', Operation) > 0 then
      Operation := StringReplace(Operation, '_', ' ', [rfReplaceAll]);

    NameText := Category + ' · ' + Operation;

    if ACount > 1 then
      NameText := NameText + ' (' + IntToStr(AIndex) + '/' + IntToStr(ACount) + ')';

    if not FLastCharWasNewLine then
      WriteLine(string.Empty, True);

    TemplateText := FToolCall;
    TemplateText := StringReplace(TemplateText, #13#10, #10, [rfReplaceAll]);
    TemplateText := StringReplace(TemplateText, #13, #10, [rfReplaceAll]);
    Lines.Text := TemplateText;

    // Register the tool call before rendering deferred placeholders
    if AStartLine = 0 then
      FPendingToolResults.Add(AName + #1 + '0' + #1 + AArgsJson);

    for I := AStartLine to Lines.Count - 1 do
    begin
      TemplateLine := Lines[I];

      // Pause rendering until the requested placeholder becomes available
      if SameText(Trim(TemplateLine), '{preview}') then
      begin
        FCurrentToolTemplateLine := I;

        if APlaceholder <> 'preview' then
          Exit;

        FCurrentToolTemplateLine := I + 1;

        if APlaceholderText <> string.Empty then
        begin
          if FToolPreviewCount > 0 then
            WriteLine(string.Empty, True);

          if APlaceholderError then
            WriteToolErrorPreview(APlaceholderText)
          else
            WriteToolPreview(APlaceholderText);

          Inc(FToolPreviewCount);
        end;

        Continue;
      end;

      if SameText(Trim(TemplateLine), '{result}') then
      begin
        FCurrentToolShowResult := True;
        FCurrentToolTemplateLine := I;

        if APlaceholder <> 'result' then
          Exit;

        FCurrentToolTemplateLine := I + 1;
        WriteToolResult(AName, APlaceholderText);
        Continue;
      end;

      if SameText(Trim(TemplateLine), '{args}') then
      begin
        WriteToolArguments(AArgsJson);
        Continue;
      end;

      WriteTemplateText(TemplateLine);
      WriteLine(string.Empty, True);
    end;

    // No more deferred placeholders remain in the template
    FCurrentToolTemplateLine := -1;
  finally
    Lines.Free;
    Data.Free;
    SetColor(tcDefault);
  end;
end;

procedure TCustomTermManager.WriteToolPreview(const APreview: string);
{$IFDEF WINDOWS}
var
  Lines: TStringList;
  I, J, FirstTab, SecondTab, LineNumber, LineNumberWidth, P, MarkerPos: integer;
  Kind, StatusChar: char;
  NumberText, LineText, CommitHash, CommitMessage, FileName: string;
{$ENDIF}
begin
  if (APreview = string.Empty) or FBatchMode then
    Exit;

  {$IFDEF WINDOWS}
  Lines := TStringList.Create;
  try
    Lines.Text := APreview;

    // Determine the required width for line numbers
    LineNumberWidth := 4;

    for J := 0 to Lines.Count - 1 do
    begin
      FirstTab := Pos(#9, Lines[J]);
      if FirstTab = 0 then
        Continue;

      SecondTab := Pos(#9, Copy(Lines[J], FirstTab + 1, MaxInt));
      if SecondTab = 0 then
        Continue;

      SecondTab := SecondTab + FirstTab;
      Kind := Lines[J][1];

      if not (Kind in ['+', '-', '=']) then
        Continue;

      NumberText := Copy(Lines[J], FirstTab + 1, SecondTab - FirstTab - 1);

      if TryStrToInt(NumberText, LineNumber) then
        if Length(NumberText) > LineNumberWidth then
          LineNumberWidth := Length(NumberText);
    end;

    EnsureNewLine;

    for I := 0 to Lines.Count - 1 do
    begin
      // Preserve the preview truncation marker between sections
      if Lines[I] = '...' then
      begin
        SetColor(tcPreviewLineNumber);
        WriteText('          ', True);
        SetColor(tcPreviewText);
        WriteLine('...', True);
        SetColor(tcDefault);
        Continue;
      end;

      FirstTab := Pos(#9, Lines[I]);
      if FirstTab = 0 then
        Continue;

      SecondTab := Pos(#9, Copy(Lines[I], FirstTab + 1, MaxInt));
      if SecondTab = 0 then
        Continue;

      SecondTab := SecondTab + FirstTab;

      Kind := Lines[I][1];
      NumberText := Copy(Lines[I], FirstTab + 1, SecondTab - FirstTab - 1);
      LineText := Copy(Lines[I], SecondTab + 1, MaxInt);

      if Kind = 'f' then
      begin
        // Print the file name with an indentation
        SetColor(tcPreviewText);
        WriteText('    ', True);
        WriteLine(LineText, True);
        SetColor(tcDefault);
        Continue;
      end;

      if Kind = 'c' then
      begin
        // Separate the commit hash from its message
        P := Pos(#9, LineText);

        if P > 0 then
        begin
          CommitHash := Copy(LineText, 1, P - 1);
          CommitMessage := Copy(LineText, P + 1, MaxInt);
        end
        else
        begin
          CommitHash := LineText;
          CommitMessage := string.Empty;
        end;

        SetColor(tcPreviewLineNumber);
        WriteText(' ' + CommitHash + '  ', True);
        SetColor(tcPreviewText);
        WriteLine(CommitMessage, True);
        SetColor(tcDefault);
        Continue;
      end;

      if Kind = 's' then
      begin
        // Separate the porcelain status from the file name
        P := Pos(#9, LineText);

        if P > 0 then
        begin
          NumberText := Copy(LineText, 1, P - 1);
          FileName := Copy(LineText, P + 1, MaxInt);
        end
        else
        begin
          NumberText := Copy(LineText, 1, 2);
          FileName := string.Empty;
        end;

        // Color each status character according to its meaning
        SetColor(tcPreviewLineNumber);
        WriteText(' ', True);

        for J := 1 to Length(NumberText) do
        begin
          StatusChar := NumberText[J];

          case StatusChar of
            'M', 'D':
              SetColor(tcPreviewRemovedMarker);
            'A':
              SetColor(tcPreviewAddedMarker);
            else
              SetColor(tcPreviewLineNumber);
          end;

          WriteText(StatusChar, True);
        end;

        // Keep file names aligned independently of status length
        SetColor(tcPreviewLineNumber);
        WriteText('  ', True);

        if Pos('A', NumberText) > 0 then
          SetColor(tcPreviewAdded)
        else if (Pos('M', NumberText) > 0) or (Pos('D', NumberText) > 0) then
          SetColor(tcPreviewRemoved)
        else
          SetColor(tcPreviewText);

        WriteLine(FileName, True);
        SetColor(tcDefault);
        Continue;
      end;

      if not TryStrToInt(NumberText, LineNumber) then
        LineNumber := 0;

      // Print the line number independently from the changed line
      SetColor(tcPreviewLineNumber);
      if LineNumber = 0 then
        WriteText('  ' + StringOfChar(' ', LineNumberWidth + 1), True)
      else
      begin
        NumberText := IntToStr(LineNumber);
        if Kind in ['+', '-'] then
          WriteText('  ' + StringOfChar(' ', LineNumberWidth - Length(NumberText)) + NumberText + ' ', True)
        else
          WriteText('  ' + StringOfChar(' ', LineNumberWidth - Length(NumberText)) + NumberText + '  ', True);
      end;

      case Kind of
        '+':
        begin
          SetColor(tcPreviewAddedMarker);
          WriteText('+', True);
          SetColor(tcPreviewAdded);
          WriteText(' ' + LineText, True);
        end;
        '-':
        begin
          SetColor(tcPreviewRemovedMarker);
          WriteText('-', True);
          SetColor(tcPreviewRemoved);
          WriteText(' ' + LineText, True);
        end;
        else
        begin
          SetColor(tcPreviewLineNumber);
          WriteText(' ', True);
          SetColor(tcPreviewText);

          MarkerPos := Pos(' [limit ', LineText);
          if MarkerPos > 0 then
          begin
            WriteText(Copy(LineText, 1, MarkerPos - 1), True);
            SetColor(tcPreviewLineNumber);
            WriteText(Copy(LineText, MarkerPos, MaxInt), True);
          end
          else
            WriteText(LineText, True);
        end;
      end;

      // Reset line colors before moving to the next line
      SetColor(tcDefault);
      WriteLine(string.Empty, True);
    end;
  finally
    SetColor(tcDefault);
    Lines.Free;
  end;
  {$ENDIF}
end;

procedure TCustomTermManager.WriteToolErrorPreview(const APreview: string);
{$IFDEF WINDOWS}
var
  Lines: TStringList;
  FirstTab, SecondTab, P, I: integer;
  LineText, ErrorType, ErrorMessage: string;
{$ENDIF}
begin
  if (APreview = string.Empty) or FBatchMode then
    Exit;

  {$IFDEF WINDOWS}
  Lines := TStringList.Create;
  try
    Lines.Text := APreview;

    if Lines.Count = 0 then
      Exit;

    FirstTab := Pos(#9, Lines[0]);
    if FirstTab = 0 then
      Exit;

    SecondTab := Pos(#9, Copy(Lines[0], FirstTab + 1, MaxInt));
    if SecondTab = 0 then
      Exit;

    SecondTab := SecondTab + FirstTab;
    LineText := Copy(Lines[0], SecondTab + 1, MaxInt);

    P := Pos(#9, LineText);
    if P > 0 then
    begin
      ErrorType := Copy(LineText, 1, P - 1);
      ErrorMessage := Copy(LineText, P + 1, MaxInt);
    end
    else
    begin
      ErrorType := LineText;
      ErrorMessage := string.Empty;
    end;

    EnsureNewLine;

    // Render the error badge and message consistently for every tool
    SetColor(tcErrorBadge);
    WriteText('[' + ErrorType + ']', True);

    if ErrorMessage <> string.Empty then
    begin
      SetColor(tcPreviewRemoved);
      WriteText(' ' + ErrorMessage, True);
    end;

    SetColor(tcDefault);
    WriteLine(string.Empty, True);

    // Render additional error details as regular preview text
    for I := 1 to Lines.Count - 1 do
    begin
      SetColor(tcPreviewText);
      WriteText('    ', True);
      WriteLine(Lines[I], True);
      SetColor(tcDefault);
    end;
  finally
    SetColor(tcDefault);
    Lines.Free;
  end;
  {$ENDIF}
end;

procedure TCustomTermManager.WriteToolArguments(const AArgsJson: string);
const
  MAX_VALUE_LENGTH = 160;
var
  Data: TJSONData;
  Obj: TJSONObject;
  Item: TJSONData;
  Key, Value, OutputText: string;
  I: integer;
begin
  // Hide arguments when detailed output is disabled
  if not FShowToolOutput then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(AArgsJson);
    except
      Data := nil;
    end;

    if Data = nil then
    begin
      if FShowToolOutput then
      begin
        OutputText := AArgsJson;
        if Assigned(FAgent) then
          OutputText := OutputText.Preview(FAgent.PreviewLimit);

        SetColor(tcToolString);
        WriteLine(OutputText, True);
      end;
      Exit;
    end;

    if FShowToolOutput then
    begin
      // Print JSON with indentation and the agent preview limit
      OutputText := Data.FormatJSON([], 2);
      if Assigned(FAgent) then
        OutputText := OutputText.Preview(FAgent.PreviewLimit);

      SetColor(tcToolKey);
      WriteLine(rsTermToolArguments, True);
      WriteToolJson(OutputText);
      Exit;
    end;

    // Compact mode only displays useful scalar arguments
    if Data.JSONType <> jtObject then
      Exit;

    Obj := TJSONObject(Data);

    for I := 0 to Obj.Count - 1 do
    begin
      Key := LowerCase(Obj.Names[I]);
      Item := Obj.Items[I];

      // Skip large payload fields
      if (Key = 'content') or (Key = 'patch') or (Key = 'old_string') or (Key = 'new_string') or
        (Key = 'script') or (Key = 'diff') then
        Continue;

      // Skip fields already displayed in the tool header
      if (Key = FCurrentToolPrimaryArg) or (Key = 'path') or (Key = 'file') or (Key = 'filename') or
        (Key = 'command') or (Key = 'url') or (((SameText(FCurrentToolName, 'move_file')) or (SameText(FCurrentToolName, 'copy_file'))) and
        ((Key = 'source') or (Key = 'destination'))) then
        Continue;

      if Item.JSONType in [jtObject, jtArray] then
        Continue;

      Value := Item.AsString;

      if Length(Value) > MAX_VALUE_LENGTH then
        Value := Copy(Value, 1, MAX_VALUE_LENGTH) + '...';

      if Key <> string.Empty then
        Key[1] := UpCase(Key[1]);

      SetColor(tcToolKey);
      WriteText(Key + ': ', True);

      if Item.JSONType = jtString then
        SetColor(tcToolString)
      else
        SetColor(tcToolValue);

      WriteLine(Value, True);
    end;
  finally
    Data.Free;
    SetColor(tcDefault);
  end;
end;

procedure TCustomTermManager.WriteToolJson(const AJson: string);
var
  I, J, TokenStart: integer;
  Token, LastKey: string;
  IsKey: boolean;
  Color: TTermColor;
begin
  I := 1;
  LastKey := string.Empty;

  while I <= Length(AJson) do
  begin
    if AJson[I] = '"' then
    begin
      TokenStart := I;
      Inc(I);

      // Find the end of the JSON string, respecting escaped quotes
      while I <= Length(AJson) do
      begin
        if AJson[I] = '\' then
          Inc(I, 2)
        else if AJson[I] = '"' then
        begin
          Inc(I);
          Break;
        end
        else
          Inc(I);
      end;

      Token := Copy(AJson, TokenStart, I - TokenStart);
      J := I;

      while (J <= Length(AJson)) and (AJson[J] in [' ', #9, #10, #13]) do
        Inc(J);

      IsKey := (J <= Length(AJson)) and (AJson[J] = ':');

      if IsKey then
      begin
        SetColor(tcToolKey);
        WriteText(Token, True);
        LastKey := LowerCase(Copy(Token, 2, Length(Token) - 2));
      end
      else
      begin
        if LastKey = 'content' then
          Color := tcToolContent
        else
          Color := tcToolString;

        SetColor(Color);
        WriteText(Token, True);
        LastKey := string.Empty;
      end;

      Continue;
    end;

    if AJson[I] in ['{', '}', '[', ']', ',', ':'] then
    begin
      SetColor(tcDefault);
      WriteText(AJson[I], True);
      Inc(I);
      Continue;
    end;

    if AJson[I] in ['-', '0'..'9', 't', 'f', 'n'] then
    begin
      TokenStart := I;

      while (I <= Length(AJson)) and not (AJson[I] in [' ', #9, #10, #13, ',', ']', '}']) do
        Inc(I);

      SetColor(tcToolValue);
      WriteText(Copy(AJson, TokenStart, I - TokenStart), True);
      LastKey := string.Empty;
      Continue;
    end;

    SetColor(tcDefault);
    WriteText(AJson[I], True);
    Inc(I);
  end;

  SetColor(tcDefault);
  WriteLine(string.Empty, True);
end;

procedure TCustomTermManager.WriteToolResult(const AName, AResult: string);
var
  Data: TJSONData;
  ResultText: string;
begin
  // Skip results that are not requested by the template or output settings
  if not FCurrentToolShowResult then
    Exit;

  if not FShowToolOutput then
    Exit;

  EnsureNewLine;

  SetColor(tcToolKey);
  WriteText('Result: ', True);

  Data := nil;
  try
    if AResult.IsJson then
    begin
      Data := GetJSON(AResult);
      ResultText := Data.FormatJSON([], 2);
    end
    else
      ResultText := AResult;

    // Apply the agent preview limit only to detailed output
    if Assigned(FAgent) then
      ResultText := ResultText.Preview(FAgent.PreviewLimit);

    if AResult.IsJson then
      WriteToolJson(ResultText)
    else
    begin
      SetColor(tcToolString);
      WriteLine(ResultText, True);
    end;
  finally
    Data.Free;
  end;

  SetColor(tcDefault);
  FCurrentToolShowResult := False;
end;

procedure TCustomTermManager.HandleAgentLog(Sender: TObject; const AText: string);
var
  PreviewPrefix, PendingEntry, PendingName: string;
  I, SeparatorPos: integer;
begin
  // Suppress short tool result previews for all pending tool calls
  for I := 0 to FPendingToolResults.Count - 1 do
  begin
    PendingEntry := FPendingToolResults[I];
    SeparatorPos := Pos(#1, PendingEntry);

    if SeparatorPos = 0 then
      Continue;

    PendingName := Copy(PendingEntry, 1, SeparatorPos - 1);
    PreviewPrefix := '[' + PendingName + '] ';

    if Copy(AText, 1, Length(PreviewPrefix)) = PreviewPrefix then
    begin
      if Assigned(FPrevAgentOnLog) then
        FPrevAgentOnLog(Sender, AText);
      Exit;
    end;
  end;

  // Logs must not be separated by blank lines
  CloseThinking;
  EnsureNewLine;

  SetColor(tcLog);
  try
    WriteText(AText, True);
  finally
    SetColor(tcDefault);
  end;

  // Forward the log to the original user handler
  if Assigned(FPrevAgentOnLog) then
    FPrevAgentOnLog(Sender, AText);
end;

procedure TCustomTermManager.HandleAgentContextUsage(Sender: TObject; AUsed, ATotal: integer);
begin
  // Refresh the native title using the current agent counters
  UpdateConsoleTitle;

  if Assigned(FPrevAgentOnContextUsage) then
    FPrevAgentOnContextUsage(Sender, AUsed, ATotal);
end;

procedure TCustomTermManager.HandleAgentFinish(Sender: TObject; AReason: TAgentFinishReason; const AAnswer, AErrorMsg: string);
var
  Streamed: boolean;
  Stats: TAgentRunStats;
  TotalOps: integer;
  Summary: string;
  PromptSpeed: double;
  EvalSpeed: double;
begin
  if FBatchMode then
  begin
    // Store the final agent response and exit status
    FAgentResult := AAnswer;
    if AErrorMsg <> string.Empty then
      FAgentError := AErrorMsg;

    case AReason of
      afrSuccess:
      begin
        if FAgentError = string.Empty then
          FLastExitCode := 0
        else
          FLastExitCode := 1;
      end;

      afrMaxSteps:
      begin
        FLastExitCode := 2;
        if FAgentError = string.Empty then
          FAgentError := rsTermAgentMaxStepsReached;
      end;

      afrCancelled:
      begin
        FLastExitCode := 130;
        if FAgentError = string.Empty then
          FAgentError := rsCancelledByUser;
      end;

      afrError, afrModelNotSet:
      begin
        FLastExitCode := 1;
        if FAgentError = string.Empty then
          FAgentError := rsTermAgentExecutionFailed;
      end;
      else
        ;
    end;

    FInThinking := False;
    FFinishToolCalled := False;

    if Assigned(FPrevAgentOnFinish) then
      FPrevAgentOnFinish(Sender, AReason, AAnswer, AErrorMsg);

    Exit;
  end;

  {$IFDEF WINDOWS}
  // Restore the output viewport before finishing the response
  EnsureOutputVisible;
  {$ENDIF}

  if FUseStreamingMarkdown then
    ProcessMarkdownStream(string.Empty, True)
  else
    ProcessMarkdownChunk(string.Empty, True);

  CloseThinking;

  {$IFDEF WINDOWS}
  // Flush all deferred output before displaying the next prompt
  FlushPendingOutput;
  {$ENDIF}

  // Guarantee default color even if CloseThinking was bypassed
  SetColor(tcDefault);
  Streamed := Assigned(FAgent) and FAgent.Streaming;
  case AReason of
    afrSuccess:
    begin
      // Signal empty response so the user is not left with silence
      if AAnswer = '' then
      begin
        SetColor(tcWarnBadge);
        WriteText('[' + rsTermEmptyResponseFromModel + ']', True);
        SetColor(tcDefault);
        WriteLine('', True);
      end
      else if not Streamed then
        WriteLine(AAnswer, False)
      else if not FLastCharWasNewLine then
        WriteLine('', False);

      // Print run statistics after the final answer
      if Assigned(FAgent) and FShowAgentStats then
      begin
        Stats := FAgent.RunStats;
        TotalOps := Stats.ToolCount + Stats.ThinkingCount + Stats.AnswerCount;

        PromptSpeed := 0;
        EvalSpeed := 0;

        if (Stats.PromptMs > 0) and (Stats.PromptEvalTokens > Stats.CachedTokens) then
          PromptSpeed := (Stats.PromptEvalTokens - Stats.CachedTokens) * 1000 / Stats.PromptMs;

        if Stats.EvalMs > 0 then
          EvalSpeed := Stats.EvalTokens * 1000 / Stats.EvalMs;

        Summary := FAgentStatsFormat;
        Summary := StringReplace(Summary, '{duration}', FormatElapsed(Stats.TotalMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{ops}', IntToStr(TotalOps), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{tool_count}', IntToStr(Stats.ToolCount), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{tool_duration}', FormatElapsed(Stats.ToolMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{thinking_count}', IntToStr(Stats.ThinkingCount), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{thinking_duration}', FormatElapsed(Stats.ThinkingMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{answer_count}', IntToStr(Stats.AnswerCount), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{answer_duration}', FormatElapsed(Stats.AnswerMs), [rfReplaceAll]);

        // Ollama usage statistics
        Summary := StringReplace(Summary, '{prompt_tokens}', FormatTokenCountK(Stats.PromptTokens), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{eval_tokens}', FormatTokenCountK(Stats.EvalTokens), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{total_tokens}', FormatTokenCountK(Stats.PromptTokens + Stats.EvalTokens),
          [rfReplaceAll]);
        Summary := StringReplace(Summary, '{cached_tokens}', FormatTokenCountK(Stats.CachedTokens), [rfReplaceAll]);

        // Current context usage
        Summary := StringReplace(Summary, '{context_used}', FormatTokenCountK(FAgent.ContextUsed), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{context_total}', FormatTokenCountK(FAgent.ContextTotal), [rfReplaceAll]);

        Summary := StringReplace(Summary, '{prompt_duration}', FormatElapsed(Stats.PromptMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{eval_duration}', FormatElapsed(Stats.EvalMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{model_duration}', FormatElapsed(Stats.ModelMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{load_duration}', FormatElapsed(Stats.LoadMs), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{prompt_speed}', FormatFloat('0.0', PromptSpeed), [rfReplaceAll]);
        Summary := StringReplace(Summary, '{eval_speed}', FormatFloat('0.0', EvalSpeed), [rfReplaceAll]);

        WriteLine('', False);
        SetColor(tcAgentDone);
        WriteText(Summary, False);
        SetColor(tcDefault);
        WriteLine('', False);
      end;
    end;
    afrCancelled:
    begin
      {$IFDEF WINDOWS}
      if not FShowThinking then
        ClearThinkingWindow;
  {$ENDIF}
      WriteLine('', False);
      SetColor(tcWarnBadge);
      WriteText('[' + rsCancelledByUser + ']', True);
      SetColor(tcDefault);
      WriteLine('', True);
    end;
    afrMaxSteps:
    begin
      SetColor(tcWarnBadge);
      WriteText('[' + rsTermMaxStepsReachedBadge + ']', True);
      SetColor(tcDefault);
      WriteLine('', True);
    end;
    afrError:
    begin
      if not FLastCharWasNewLine then
        WriteLine('', True);

      SetColor(tcErrorBadge);
      WriteText('[' + rsError + AErrorMsg + ']', True);
      SetColor(tcDefault);
      WriteLine('', True);
    end;
    afrModelNotSet:
    begin
      SetColor(tcErrorBadge);
      WriteText('[' + Format(rsTermAgentNotConfigured, [AErrorMsg]) + ']', True);
      SetColor(tcDefault);
      WriteLine('', True);
    end;
    else
      ;
  end;
  // Blank line after any finish for visual separation from the next prompt
  WriteLine('', False);

  // Make the latest suggestion available to the next input prompt
  FHasPendingSuggestedInput := (AReason = afrSuccess) and (FPendingSuggestedInput <> string.Empty);

  FFinishToolCalled := False;
  if Assigned(FPrevAgentOnFinish) then
    FPrevAgentOnFinish(Sender, AReason, AAnswer, AErrorMsg);
end;

procedure TCustomTermManager.HandleAgentChatChanged(Sender: TObject);
begin
  // Restore the newly activated chat on the terminal screen
  RestoreActiveChat;

  if Assigned(FPrevAgentOnChatChanged) then
    FPrevAgentOnChatChanged(Sender);
end;

procedure TCustomTermManager.RecordShellOperation(const ACommand, AOutput: string; AIsError: boolean);
var
  Truncated, Line: string;
begin
  if not FShellHistory.Enabled then
    Exit;
  if Trim(ACommand) = '' then
    Exit;
  Truncated := AOutput;
  if Length(Truncated) > FShellHistory.MaxOutputBytes then
    Truncated := Copy(Truncated, 1, FShellHistory.MaxOutputBytes) + #10 + '[output truncated at ' +
      IntToStr(FShellHistory.MaxOutputBytes) + ' bytes]';
  if AIsError then
    Line := 'E' + #1 + ACommand + #1 + Truncated
  else
    Line := 'C' + #1 + ACommand + #1 + Truncated;
  FShellLog.Add(Line);
  while FShellLog.Count > FShellHistory.MaxEntries do
    FShellLog.Delete(0);

  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
  begin
    if FCurrentOutputMark then
      FAgent.ActiveChat.IncrementLastOutputMarkShellLogCount;

    FAgent.ActiveChat.ShellLog.Assign(FShellLog);
    FAgent.ActiveChat.MarkSessionActive;
  end;
end;

function TCustomTermManager.IsMetaCommand(const ACommand: string): boolean;
var
  Cmd, SubCmd: string;
  P: integer;
begin
  P := Pos(' ', ACommand);
  if P > 0 then
  begin
    Cmd := LowerCase(Copy(ACommand, 1, P - 1));
    SubCmd := LowerCase(Trim(Copy(ACommand, P + 1, MaxInt)));
  end
  else
  begin
    Cmd := LowerCase(ACommand);
    SubCmd := string.Empty;
  end;

  Result := (Cmd = 'cls') or (Cmd = 'clear') or (Cmd = 'new') or (Cmd = 'exit') or (Cmd = 'quit') or
    (Cmd = 'help') or (Cmd = 'h') or (Cmd = '?') or (Cmd = 'config') or (Cmd = 'settings') or (Cmd = 'get') or
    (Cmd = 'history') or (Cmd = 'skill') or (Cmd = 'skills') or ((Cmd = 'set') and ((SubCmd = 'chat') or
    (SubCmd = 'chatprompt') or (SubCmd = 'project') or (SubCmd = 'projectname') or (SubCmd = 'projectprompt') or (SubCmd = 'skill')));
end;

function TCustomTermManager.IsChatControlCommand(const ACommand: string): boolean;
var
  Cmd, SubCmd, S: string;
  P: integer;
begin
  S := Trim(ACommand);
  P := Pos(' ', S);

  if P > 0 then
  begin
    Cmd := LowerCase(Copy(S, 1, P - 1));
    S := Trim(Copy(S, P + 1, MaxInt));

    P := Pos(' ', S);
    if P > 0 then
      SubCmd := LowerCase(Copy(S, 1, P - 1))
    else
      SubCmd := LowerCase(S);
  end
  else
  begin
    Cmd := LowerCase(S);
    SubCmd := string.Empty;
  end;

  Result := (Cmd = 'cls') or (Cmd = 'clear') or ((Cmd = 'new') and (SubCmd <> 'skill')) or (Cmd = 'exit') or (Cmd = 'quit');
end;

function TCustomTermManager.BuildShellContext: string;
var
  Buf: TStringList;
  I, P: integer;
  Line, Rest, Cmd, OutText: string;
  IsErr, HasErr: boolean;
begin
  Result := '';
  if not FShellHistory.Enabled or (FShellLog.Count = 0) then
    Exit;
  Buf := TStringList.Create;
  try
    Buf.Add('Recent shell activity in the workspace:');
    Buf.Add('');
    HasErr := False;
    for I := 0 to FShellLog.Count - 1 do
    begin
      Line := FShellLog[I];
      if Length(Line) < 3 then
        Continue;
      IsErr := Line[1] = 'E';
      if IsErr then
        HasErr := True;
      Rest := Copy(Line, 3, MaxInt);
      P := Pos(#1, Rest);
      if P = 0 then
        Continue;
      Cmd := Copy(Rest, 1, P - 1);
      OutText := Copy(Rest, P + 1, MaxInt);
      Buf.Add('$ ' + Cmd);
      while (Length(OutText) > 0) and (OutText[Length(OutText)] in [#10, #13]) do
        Delete(OutText, Length(OutText), 1);
      if OutText <> '' then
        Buf.Add(OutText);
      Buf.Add('');
    end;
    if HasErr then
      Buf.Add(rsTermShellHistoryErrorHint);
    Result := Buf.Text;
  finally
    Buf.Free;
  end;
end;

procedure TCustomTermManager.HandleAgentAskUser(Sender: TObject; const AQuestion: string; var AAnswer: string; var AAllow: boolean);
begin
  // Interactive input is unavailable in batch mode
  if FBatchMode then
  begin
    AAllow := False;
    AAnswer := string.Empty;
    FAgentError := rsTermBatchInputUnavailable;
    Exit;
  end;

  // When host provided own handler, let it run and skip interactive prompt
  if Assigned(FPrevAgentOnAskUser) then
  begin
    FPrevAgentOnAskUser(Sender, AQuestion, AAnswer, AAllow);
    Exit;
  end;

  AAllow := True;
  AAnswer := string.Empty;
  FAskUserCancelled := False;
  FAskUserInput := True;

  try
    // Close any open thinking or content lines before prompting
    CloseThinking;
    if not FLastCharWasNewLine then
      WriteLine(string.Empty, False);

    AAnswer := ReadLine;

    if FAskUserCancelled then
    begin
      AAnswer := string.Empty;
      AAllow := False;

      // Cancel the active agent execution
      if Assigned(FAgent) then
        FAgent.Cancel;

      if Assigned(FAgent.ActiveChat) then
        FAgent.ActiveChat.PromptDraft := string.Empty;
    end;
  finally
    {$IFDEF WINDOWS}
    // Consume Escape state left by the question input handler
    GetAsyncKeyState(VK_ESCAPE);
  {$ENDIF}
    FEscPending := False;
    FExitEscPending := False;
    FAskUserInput := False;
    FAskUserCancelled := False;
  end;
end;

procedure TCustomTermManager.HandleAgentSuggestInput(Sender: TObject; const AText: string);
begin
  // Replace the previous suggestion with the latest one
  FPendingSuggestedInput := AText;

  if Assigned(FPrevAgentOnSuggestInput) then
    FPrevAgentOnSuggestInput(Sender, AText);
end;

procedure TCustomTermManager.WriteText(const AText: string; AIsStderr: boolean);
var
  {$IFDEF WINDOWS}
  Utf8: rawbytestring;
  ScreenInfo: TConsoleScreenBufferInfo;
  ConsoleHandle: THandle;
  {$ENDIF}
  Sanitized: string;
begin
  if AText = '' then
    Exit;
  try
    Sanitized := AText;

    if FStripEmoji then
      Sanitized := StripEmojiChars(Sanitized);

    if FStripSpecialChars then
      Sanitized := Sanitized.NormalizeTerminalText;
  except
    // Text processing may fail on malformed UTF-8, fall back to raw text
    Sanitized := AText;
  end;

  AppendChatOutput(Sanitized);
  TrackOutputState(Sanitized);

  // Suppress terminal output in batch mode
  if FBatchMode then
    Exit;

  {$IFDEF WINDOWS}
  ConsoleHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  ScreenInfo := Default(TConsoleScreenBufferInfo);

  if GetConsoleScreenBufferInfo(ConsoleHandle, ScreenInfo) then
  begin
    // Defer output while the user is viewing previous console lines
    if (ScreenInfo.dwCursorPosition.Y > ScreenInfo.srWindow.Bottom) and FKeepScrollPosition then
    begin
      FPendingOutput.Add(
        Chr(Ord(FCurrentColor)) + Chr(Ord(AIsStderr)) + Sanitized);
    end
    else
    begin
      // Follow the output cursor when scroll position preservation is disabled
      if not FKeepScrollPosition then
        EnsureOutputVisible;

      // Flush previous output before writing the current chunk
      FlushPendingOutput;

      Utf8 := UTF8Encode(Sanitized);
      try
        if AIsStderr then
          WriteUtf8ToHandle(GetStdHandle(STD_ERROR_HANDLE), Utf8)
        else
          WriteUtf8ToHandle(ConsoleHandle, Utf8);
      except
        ; // Console may be detached, keep the agent loop alive
      end;
    end;
  end
  else
  begin
    Utf8 := UTF8Encode(Sanitized);
    try
      if AIsStderr then
        WriteUtf8ToHandle(GetStdHandle(STD_ERROR_HANDLE), Utf8)
      else
        WriteUtf8ToHandle(ConsoleHandle, Utf8);
    except
      ; // Console may be detached, keep the agent loop alive
    end;
  end;
  {$ELSE}
  try
    if AIsStderr then
    begin
      Write(ErrOutput, Sanitized);
      Flush(ErrOutput);
    end
    else
    begin
      Write(Output, Sanitized);
      Flush(Output);
    end;
  except
    ; // Output stream may be closed, keep the agent loop alive
  end;
  {$ENDIF}
  if Assigned(FOnOutput) and not FRestoringChat then
  try
    FOnOutput(Self, AText, AIsStderr);
  except
    ; // Host handler must not break the agent loop
  end;
end;

procedure TCustomTermManager.WriteLine(const AText: string; AIsStderr: boolean);
begin
  WriteText(AText + LineEnding, AIsStderr);
  FLastCharWasNewLine := True;
end;

procedure TCustomTermManager.EnsureNewLine;
begin
  if not FLastCharWasNewLine then
    WriteLine(string.Empty, True);
end;

procedure TCustomTermManager.EnsureBlankLine;
begin
  EnsureNewLine;

  if not FLastLineWasBlank then
    WriteLine(string.Empty, True);
end;

procedure TCustomTermManager.BeginOutputBlock;
begin
  EnsureBlankLine;
end;

function TCustomTermManager.GetEffectivePath: string;
begin
  if FPath <> '' then
    Result := FPath
  else
    Result := ExcludeTrailingPathDelimiter(GetCurrentDir);
  // Keep drive root as C:\ instead of C: like cmd.exe
  {$IFDEF WINDOWS}
  if (Length(Result) = 2) and (Result[2] = ':') then
    Result := Result + PathDelim;
  {$ENDIF}
end;

function TCustomTermManager.GetShellByPrefix(APrefix: char): string;
var
  EnvPath: string;
begin
  case APrefix of
    '#':
    begin
      EnvPath := SysUtils.GetEnvironmentVariable('PATH');
      {$IFDEF WINDOWS}
      Result := FileSearch('pwsh.exe', EnvPath);
      if Result = string.Empty then
        Result := 'powershell.exe';
  {$ELSE}
      Result := FileSearch('pwsh', EnvPath);
  {$ENDIF}
    end;

    '@':
    {$IFDEF WINDOWS}
      Result := 'cmd.exe';
  {$ELSE}
      Result := string.Empty;
  {$ENDIF}

    '%':
    begin
      {$IFDEF WINDOWS}
      EnvPath := SysUtils.GetEnvironmentVariable('PATH');
      Result := FileSearch('bash.exe', EnvPath);
  {$ELSE}
      Result := '/bin/bash';
  {$ENDIF}
    end;

    else
      Result := string.Empty;
  end;
end;

function TCustomTermManager.GetShellSymbol: string;
begin
  case DetectShellFamily(FShellExec) of
    sfCmd: Result := '@';
    sfPowerShell: Result := '#';
    sfUnix: Result := '%';
    else
      Result := '!';
  end;
end;

function TCustomTermManager.GetPromptText: string;
var
  ModelName, DefaultLabel, CtxUsed, CtxTotal, CtxPercent, Ctx, CtxKb, CtxUsedKb, CtxTotalKb: string;
  InfoLabel, InfoCtx, ChatName, ChatIndex, ModeName, PlanText: string;
  PlanStatus: string;
  PlanData, StepsData, SubstepsData: TJSONData;
  PlanObj, StepObj: TJSONObject;
  Steps, Substeps: TJSONArray;
  HasContext: boolean;
  I, ChatPosition, ChatCount: integer;
  CurrentStep, CurrentSubstep: integer;
begin
  Result := FPrompt;

  // Normalize path delimiters in the template before replacing placeholders
  Result := StringReplace(Result, '\', PathDelim, [rfReplaceAll]);
  Result := StringReplace(Result, '/', PathDelim, [rfReplaceAll]);

  DefaultLabel := string(FDefaultModelLabel);
  if DefaultLabel = '' then
    DefaultLabel := 'plainconsole';

  if Assigned(FAgent) then
  begin
    // Model name, empty when not selected
    ModelName := FAgent.ModelName;
    // Context detection: total > 0 means we know the real window size
    HasContext := FAgent.ContextTotal > 0;
    // Individual placeholders always return numeric values, 0 when unknown
    CtxUsed := IntToStr(FAgent.ContextUsed);
    CtxTotal := IntToStr(FAgent.ContextTotal);
    CtxPercent := IntToStr(FAgent.ContextPercent);
    Ctx := CtxUsed + '/' + CtxTotal;
    CtxUsedKb := IntToStr(FAgent.ContextUsedKb);
    CtxTotalKb := IntToStr(FAgent.ContextTotalKb);
    CtxKb := CtxUsedKb + '/' + CtxTotalKb + 'K';
  end
  else
  begin
    // No agent attached, all values default to 0
    ModelName := '';
    HasContext := False;
    CtxUsed := '0';
    CtxTotal := '0';
    CtxPercent := '0';
    Ctx := '0';
    CtxUsedKb := '0';
    CtxTotalKb := '0';
    CtxKb := '0';
  end;

  // Combined info badge: [model: ctx] when context is known, [plainconsole] otherwise
  if ModelName <> '' then
    InfoLabel := ModelName
  else
    InfoLabel := DefaultLabel;
  if HasContext then
    InfoCtx := ': ' + CtxKb + ' ' + CtxPercent + '%'
  else
    InfoCtx := '';
  Result := StringReplace(Result, '{info}', InfoLabel + InfoCtx, [rfReplaceAll]);

  if Assigned(FAgent) then
    ModeName := AgentModeToString(FAgent.Mode)
  else
    ModeName := AgentModeToString(amTask);

  // Build the compact plan status for the prompt
  PlanText := string.Empty;
  PlanData := nil;
  try
    try
      // Show plan status only in planning and interview modes
      if Assigned(FAgent) and (FAgent.Mode in [amPlan, amInterview]) and Assigned(FAgent.ActiveChat) and
        not FAgent.ActiveChat.Plan.IsEmpty then
      begin
        PlanData := GetJSON(FAgent.ActiveChat.Plan.ToJSON);

        if PlanData is TJSONObject then
        begin
          PlanObj := TJSONObject(PlanData);
          PlanStatus := PlanObj.Get('status', string.Empty);

          if PlanStatus = 'completed' then
            PlanText := 'completed'
          else
          begin
            StepsData := PlanObj.Find('steps');

            if StepsData is TJSONArray then
            begin
              Steps := TJSONArray(StepsData);
              CurrentStep := PlanObj.Get('current_step', -1);
              CurrentSubstep := PlanObj.Get('current_substep', -1);

              if (CurrentStep >= 0) and (CurrentStep < Steps.Count) then
              begin
                if Steps.Items[CurrentStep].JSONType = jtObject then
                begin
                  StepObj := TJSONObject(Steps.Items[CurrentStep]);
                  SubstepsData := StepObj.Find('substeps');

                  if SubstepsData is TJSONArray then
                  begin
                    Substeps := TJSONArray(SubstepsData);

                    if (Substeps.Count > 0) and (CurrentSubstep >= 0) and (CurrentSubstep < Substeps.Count) then
                      PlanText := IntToStr(CurrentStep + 1) + '.' + IntToStr(CurrentSubstep + 1) +
                        '/' + IntToStr(Steps.Count)
                    else
                      PlanText := IntToStr(CurrentStep + 1) + '/' + IntToStr(Steps.Count);
                  end
                  else
                    PlanText := IntToStr(CurrentStep + 1) + '/' + IntToStr(Steps.Count);
                end;
              end;
            end;
          end;
        end;
      end;
    except
      PlanText := string.Empty;
    end;
  finally
    PlanData.Free;
  end;

  // Individual placeholders for custom templates
  Result := StringReplace(Result, '{model}', ModelName, [rfReplaceAll]);
  Result := StringReplace(Result, '{default}', DefaultLabel, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_used}', CtxUsed, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_total}', CtxTotal, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_percent}', CtxPercent, [rfReplaceAll]);
  Result := StringReplace(Result, '{context}', Ctx, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_used_kb}', CtxUsedKb, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_total_kb}', CtxTotalKb, [rfReplaceAll]);
  Result := StringReplace(Result, '{context_kb}', CtxKb, [rfReplaceAll]);
  Result := StringReplace(Result, '{path}', GetEffectivePath, [rfReplaceAll]);
  Result := StringReplace(Result, '{shell}', GetShellSymbol, [rfReplaceAll]);
  Result := StringReplace(Result, '{mode}', ModeName, [rfReplaceAll]);
  Result := StringReplace(Result, '{plan}', PlanText, [rfReplaceAll]);

  if Assigned(FAgent) then
    Result := StringReplace(Result, '{project}', FAgent.ProjectName, [rfReplaceAll])
  else
    Result := StringReplace(Result, '{project}', string.Empty, [rfReplaceAll]);

  ChatName := string.Empty;
  ChatIndex := '0/0';

  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
  begin
    ChatName := FAgent.ActiveChat.Name;
    ChatCount := 0;
    ChatPosition := 0;

    for I := 0 to FAgent.ChatCount - 1 do
    begin
      if FAgent.Chats[I].Archive then
        Continue;

      Inc(ChatCount);

      if FAgent.Chats[I] = FAgent.ActiveChat then
        ChatPosition := ChatCount;
    end;

    if FAgent.ActiveChat.Archive then
      ChatIndex := rsTermChatsArchiveHeader
    else if ChatPosition > 0 then
      ChatIndex := IntToStr(ChatPosition) + '/' + IntToStr(ChatCount);
  end;

  Result := StringReplace(Result, '{chat}', ChatName, [rfReplaceAll]);
  Result := StringReplace(Result, '{chatindex}', ChatIndex, [rfReplaceAll]);

  // Remove redundant spaces immediately inside square brackets
  I := 1;
  while I <= Length(Result) do
  begin
    if Result[I] = '[' then
    begin
      Inc(I);
      while (I <= Length(Result)) and (Result[I] = ' ') do
        Delete(Result, I, 1);
    end
    else if Result[I] = ']' then
    begin
      while (I > 1) and (Result[I - 1] = ' ') do
      begin
        Delete(Result, I - 1, 1);
        Dec(I);
      end;
    end;

    Inc(I);
  end;
end;

procedure TCustomTermManager.DoRoute(const ALine, APayload: string; var AKind: TTermInputKind; var AAllow: boolean);
begin
  if Assigned(FOnRoute) then
    FOnRoute(Self, ALine, APayload, AKind, AAllow);
end;

procedure TCustomTermManager.DoOutput(const AText: string; AIsStderr: boolean);
var
  I, Start, BreakLength: integer;
begin
  // Accumulate output of the currently running command for the shell log
  if FCapturing and FShellHistory.Enabled then
  begin
    if Length(FCaptureOutput) < FShellHistory.MaxOutputBytes * 2 then
      FCaptureOutput := FCaptureOutput + AText;
    if AIsStderr then
      FCaptureError := True;
  end;

  if not AIsStderr then
  begin
    WriteText(AText, False);
    Exit;
  end;

  // Preserve native PowerShell error colors
  if DetectShellFamily(FShellExec) = sfPowerShell then
  begin
    WriteText(AText, True);
    Exit;
  end;

  // Color non-empty error text without coloring line breaks
  Start := 1;
  I := 1;

  while I <= Length(AText) do
  begin
    if AText[I] in [#10, #13] then
    begin
      if I > Start then
      begin
        SetColor(tcErrorBadge);
        try
          WriteText(Copy(AText, Start, I - Start), True);
        finally
          SetColor(tcDefault);
        end;
      end;

      BreakLength := 1;
      if (AText[I] = #13) and (I < Length(AText)) and (AText[I + 1] = #10) then
        BreakLength := 2;

      WriteText(Copy(AText, I, BreakLength), True);
      Inc(I, BreakLength);
      Start := I;
    end
    else
      Inc(I);
  end;

  if Start <= Length(AText) then
  begin
    SetColor(tcErrorBadge);
    try
      WriteText(Copy(AText, Start, MaxInt), True);
    finally
      SetColor(tcDefault);
    end;
  end;
end;

procedure TCustomTermManager.DoAgentExecute(const AText: string);
begin
  if Assigned(FOnAgentExecute) then
    FOnAgentExecute(Self, AText);
end;

procedure TCustomTermManager.DoExit(AExitCode: integer);
begin
  if Assigned(FOnExit) then
    FOnExit(Self, AExitCode);
end;

function TCustomTermManager.IsExternalCommand(const AName: string): boolean;
var
  EnvPath, SearchName: string;
  HasPath: boolean;
begin
  HasPath := ExtractFilePath(AName) <> string.Empty;

  // Resolve the executable relative to the effective working directory
  if AName.IsPathAbsolute then
    SearchName := AName
  else
    SearchName := IncludeTrailingPathDelimiter(GetEffectivePath) + AName;

  Result := FileExists(SearchName);

  {$IFDEF WINDOWS}
  if not Result then
    Result := FileExists(SearchName + '.exe') or FileExists(SearchName + '.bat') or FileExists(SearchName + '.cmd') or
      FileExists(SearchName + '.com');
  {$ENDIF}

  if Result or HasPath then
    Exit;

  // Search executable files in PATH
  EnvPath := SysUtils.GetEnvironmentVariable('PATH');
  Result := FileSearch(AName, EnvPath) <> '';

  {$IFDEF WINDOWS}
  Result := Result or (FileSearch(AName + '.exe', EnvPath) <> '') or (FileSearch(AName + '.bat', EnvPath) <> '') or
    (FileSearch(AName + '.cmd', EnvPath) <> '') or (FileSearch(AName + '.com', EnvPath) <> '');
  {$ENDIF}
end;

function TCustomTermManager.IsPowerShellCommand(const ACommand: string): boolean;
const
  POWERSHELL_BUILTINS =
    // Language keywords
    '|begin|break|catch|class|continue|data|define|do|dynamicparam|' +
    'else|elseif|end|exit|filter|finally|for|foreach|from|function|' +
    'if|in|param|process|return|sequence|switch|throw|trap|try|until|' + 'using|var|while|clean|' +

    // Files and directories
    'get-childitem|gci|dir|ls|get-item|gi|new-item|ni|set-item|si|' + 'clear-item|cli|invoke-item|ii|get-content|gc|cat|type|' +
    'set-content|sc|add-content|ac|clear-content|clc|' + 'remove-item|ri|copy-item|copy|cpi|move-item|move|mi|' +
    'rename-item|ren|rni|test-path|resolve-path|join-path|' + 'split-path|convert-path|new-itemproperty|remove-itemproperty|' +
    'get-itemproperty|gp|set-itemproperty|sp|clear-itemproperty|clp|' +

    // System information and management
    'get-computerinfo|get-ciminstance|get-wmiobject|gwmi|' + 'get-hotfix|get-eventlog|get-winevent|get-culture|get-uiculture|' +
    'get-timezone|get-date|get-location|gl|pwd|set-location|sl|cd|' + 'push-location|pushd|pop-location|popd|get-host|hostname|' +
    'get-osversion|get-executionpolicy|set-executionpolicy|' +

    // Processes and services
    'get-process|gps|ps|start-process|saps|stop-process|kill|spps|' + 'get-service|gsv|start-service|sasv|stop-service|spsv|' +
    'restart-service|new-service|remove-service|wait-process|' +

    // Variables, aliases and environment
    'get-variable|gv|set-variable|sv|new-variable|nv|remove-variable|rv|' +
    'get-alias|gal|set-alias|sal|new-alias|nal|remove-alias|rmal|' + 'get-psdrive|new-psdrive|remove-psdrive|set-location|' +

    // Pipelines and object processing
    'select-object|select|where-object|where|?|foreach-object|%|' +
    'forEach|measure-object|measure|sort-object|sort|group-object|group|' + 'compare-object|diff|tee-object|tee|get-member|gm|' +
    'select-string|sls|out-null|out-string|out-file|out-host|' + 'write-output|echo|write-host|write-error|write-warning|' +
    'write-verbose|write-debug|write-progress|' +

    // Formatting
    'format-table|ft|format-list|fl|format-wide|fw|format-custom|' +

    // Data conversion and serialization
    'convertto-json|convertfrom-json|convertto-xml|convertfrom-json|' + 'convertfrom-csv|convertto-csv|export-csv|import-csv|' +
    'export-clixml|import-clixml|export-psdatafile|import-psdatafile|' +
    'export-pfxcertificate|convertto-securestring|convertfrom-securestring|' +

    // Modules and commands
    'get-command|gcm|invoke-command|icm|invoke-expression|iex|' + 'get-help|help|man|update-help|save-help|' +
    'get-module|gmo|import-module|ipmo|remove-module|rmo|' + 'install-module|uninstall-module|update-module|' +
    'get-installedmodule|find-module|register-psrepository|' +

    // History and console
    'clear-host|cls|clear-history|history|h|ghy|invoke-history|r|' + 'get-history|start-transcript|stop-transcript|' +
    'get-clipboard|set-clipboard|read-host|' +

    // Network
    'test-connection|test-netconnection|resolve-dnsname|' + 'get-netipconfiguration|get-netadapter|get-netroute|' +
    'invoke-webrequest|iwr|invoke-restmethod|irm|' + 'new-webserviceproxy|' +

    // Miscellaneous
    'start-sleep|sleep|wait-event|register-objectevent|' + 'unregister-event|get-event|new-event|remove-event|' +
    'get-random|new-guid|format-hex|select-xml|' + 'get-unique|select-object|out-default|exit-pshostprocess|' +
    'set-psdebug|trace-command|';
var
  S, CommandName, ParserCommand: string;
  P, I: integer;
  Process: TProcess;
  HasSpecialSyntax, HasEnglishChar: boolean;
begin
  Result := False;

  if DetectShellFamily(FShellExec) <> sfPowerShell then
    Exit;

  S := Trim(ACommand);
  if S = string.Empty then
    Exit;

  // Reject input without English letters
  HasEnglishChar := False;
  for I := 1 to Length(S) do
  begin
    if S[I] in ['A'..'Z', 'a'..'z'] then
    begin
      HasEnglishChar := True;
      Break;
    end;
  end;

  if not HasEnglishChar then
    Exit;

  // Detect syntax that requires PowerShell parser validation
  HasSpecialSyntax := False;
  for I := 1 to Length(S) do
  begin
    if S[I] in ['$', '@', '{', '}', '[', ']', '(', ')', '|', ';', '&', '<', '>', '`', '"', '''', '=', ':', '.', '#', #10, #13] then
    begin
      HasSpecialSyntax := True;
      Break;
    end;
  end;

  // Extract the first command name
  P := 1;
  while (P <= Length(S)) and not (S[P] in [#9, ' ']) do
    Inc(P);

  CommandName := Copy(S, 1, P - 1);
  CommandName := LowerCase(ExtractFileName(StringReplace(CommandName, '\', '/', [rfReplaceAll])));

  // Accept known commands without starting another process
  if (CommandName <> string.Empty) and (Pos('|' + CommandName + '|', POWERSHELL_BUILTINS) > 0) then
  begin
    Result := True;
    Exit;
  end;

  // Reject ordinary words before invoking the PowerShell parser
  if not HasSpecialSyntax and (Pos('-', CommandName) = 0) then
    Exit;

  // Validate syntax and identify actual PowerShell commands or constructs
  ParserCommand :=
    '$source = ''' + StringReplace(S, '''', '''''', [rfReplaceAll]) + '''; ' + '$tokens = $null; $errors = $null; ' +
    '$ast = [System.Management.Automation.Language.Parser]::ParseInput(' + '$source, [ref]$tokens, [ref]$errors); ' +

    // Reject scripts with syntax errors
    'if ($errors.Count -gt 0) { exit 1 }; ' +

    // Detect actual PowerShell language constructs
    '$languageTypes = @(' + '''AssignmentStatementAst'',' + '''IfStatementAst'',' + '''SwitchStatementAst'',' +
    '''ForStatementAst'',' + '''ForEachStatementAst'',' + '''WhileStatementAst'',' + '''DoWhileStatementAst'',' +
    '''DoUntilStatementAst'',' + '''TryStatementAst'',' + '''FunctionDefinitionAst'',' + '''TypeDefinitionAst'',' +
 '''DataStatementAst'',' + '''UsingStatementAst'',' + '''TrapStatementAst'',' + '''ReturnStatementAst'',' +
 '''BreakStatementAst'',' + '''ContinueStatementAst'',' + '''ThrowStatementAst'',' + '''ExitStatementAst''); ' +
    '$constructs = $ast.FindAll({ param($n) ' + '$languageTypes -contains $n.GetType().Name ' + '}, $true); ' +
    'if ($constructs.Count -gt 0) { exit 0 }; ' +

    // Detect standalone expressions such as environment variables
    '$expressions = $ast.FindAll({ param($n) ' + '$n -is [System.Management.Automation.Language.VariableExpressionAst] ' +
    '}, $true); ' + 'if ($expressions.Count -gt 0) { exit 0 }; ' +

    // Check command names without executing them
    '$commands = $ast.FindAll({ param($n) ' + '$n -is [System.Management.Automation.Language.CommandAst] ' +
    '}, $true); ' + 'foreach ($command in $commands) { ' + '$name = $command.GetCommandName(); ' + 'if (-not $name) { continue }; ' +

    // Require a conventional Verb-Noun command name
    'if ($name -notmatch ''^[A-Za-z][A-Za-z0-9]*-[A-Za-z][A-Za-z0-9]*$'') { continue }; ' +

    // Explicit command parameters are a strong PowerShell indicator
    '$hasParameter = $false; ' + 'foreach ($element in $command.CommandElements) { ' +
    'if ($element -is [System.Management.Automation.Language.CommandParameterAst]) ' + '{ $hasParameter = $true; break } ' +
    '}; ' + 'if ($hasParameter) { exit 0 }; ' +

    // Check whether the command is available in the current session
    'if (Get-Command -Name $name -ErrorAction SilentlyContinue) { exit 0 }; ' + '}; ' + 'exit 1';

  Process := TProcess.Create(nil);
  try
    Process.Executable := FShellExec;
    Process.Parameters.Add('-NoProfile');
    Process.Parameters.Add('-NonInteractive');
    Process.Parameters.Add('-EncodedCommand');
    Process.Parameters.Add(EncodePowerShellCommand(ParserCommand));
    Process.Options := [poWaitOnExit, poNoConsole];

    try
      Process.Execute;
      Result := Process.ExitStatus = 0;
    except
      Result := False;
    end;
  finally
    Process.Free;
  end;
end;

function TCustomTermManager.IsCmdCommand(const ACommand: string): boolean;
const
  CMD_BUILTINS =
    '|assoc|break|call|cd|chcp|chdir|cls|color|copy|date|del|dir|doskey|' +
    'echo|endlocal|erase|exit|for|ftype|goto|if|md|mkdir|mklink|move|' +
    'path|pause|popd|prompt|pushd|rd|rem|ren|rename|rmdir|set|setlocal|' + 'shift|start|time|title|type|ver|verify|vol|';
var
  S, GroupCommand, CommandName: string;
  GroupPos, P, I: integer;
  InQuotes: boolean;
begin
  Result := False;

  if DetectShellFamily(FShellExec) <> sfCmd then
    Exit;

  S := Trim(ACommand);
  if S = string.Empty then
    Exit;

  // Detect command groups only when they start the input
  if S[1] = '(' then
  begin
    GroupPos := 1;

    // Skip opening parentheses and whitespace
    while (GroupPos <= Length(S)) and (S[GroupPos] in ['(', ' ', #9, #10, #13]) do
      Inc(GroupPos);

    GroupCommand := string.Empty;

    // Extract the first command token, including quoted executable paths
    if GroupPos <= Length(S) then
    begin
      if S[GroupPos] = '"' then
      begin
        Inc(GroupPos);
        P := GroupPos;

        while (GroupPos <= Length(S)) and (S[GroupPos] <> '"') do
          Inc(GroupPos);

        GroupCommand := Copy(S, P, GroupPos - P);
      end
      else
      begin
        P := GroupPos;

        while (GroupPos <= Length(S)) and not (S[GroupPos] in [' ', #9, #10, #13, '(', ')']) do
          Inc(GroupPos);

        GroupCommand := Copy(S, P, GroupPos - P);
      end;
    end;

    GroupCommand := LowerCase(ExtractFileName(StringReplace(GroupCommand, '\', '/', [rfReplaceAll])));

    // Support batch commands prefixed with @
    while (GroupCommand <> string.Empty) and (GroupCommand[1] = '@') do
      Delete(GroupCommand, 1, 1);

    // Only route actual shell commands as command groups
    if (GroupCommand <> string.Empty) and ((Pos('|' + GroupCommand + '|', CMD_BUILTINS) > 0) or
      (FBuiltinCommands.IndexOf(GroupCommand) >= 0) or IsExternalCommand(GroupCommand)) then
      Exit(True);
  end;

  // Extract the first command token
  if S[1] = '"' then
  begin
    P := Pos('"', Copy(S, 2, MaxInt));
    if P > 0 then
      CommandName := Copy(S, 2, P - 1)
    else
      CommandName := Copy(S, 2, MaxInt);
  end
  else
  begin
    P := 1;
    while (P <= Length(S)) and not (S[P] in [#9, ' ', '&', '|', '<', '>']) do
      Inc(P);

    CommandName := Copy(S, 1, P - 1);
  end;

  CommandName := LowerCase(ExtractFileName(StringReplace(CommandName, '\', '/', [rfReplaceAll])));

  // Support batch commands prefixed with @
  while (CommandName <> string.Empty) and (CommandName[1] = '@') do
    Delete(CommandName, 1, 1);

  if Pos('|' + CommandName + '|', CMD_BUILTINS) > 0 then
    Exit(True);

  // Detect shell operators outside quotes
  InQuotes := False;
  I := 1;

  while I <= Length(S) do
  begin
    if S[I] = '^' then
    begin
      Inc(I, 2);
      Continue;
    end;

    if S[I] = '"' then
      InQuotes := not InQuotes
    else if not InQuotes and (S[I] in ['&', '|', '<', '>']) then
      Exit(True);

    Inc(I);
  end;
end;

function TCustomTermManager.IsUnixCommand(const ACommand: string): boolean;
const
  UNIX_BUILTINS =
    '|alias|bg|bind|break|builtin|caller|cd|command|compgen|complete|' +
    'continue|declare|dirs|disown|echo|enable|eval|exec|exit|export|' +
    'false|fc|fg|getopts|hash|help|history|jobs|kill|let|local|logout|' +
    'mapfile|popd|printf|pushd|pwd|read|readonly|return|set|shift|' + 'shopt|source|suspend|test|times|trap|true|type|typeset|ulimit|' +
    'umask|unalias|unset|wait|';
var
  S, CommandName: string;
  P: integer;
begin
  Result := False;

  if DetectShellFamily(FShellExec) <> sfUnix then
    Exit;

  S := Trim(ACommand);
  if S = string.Empty then
    Exit;

  // Extract the first command token
  P := 1;
  while (P <= Length(S)) and not (S[P] in [#9, ' ', ';', '|', '&', '(', ')', '<', '>']) do
    Inc(P);

  CommandName := LowerCase(Copy(S, 1, P - 1));
  CommandName := ExtractFileName(StringReplace(CommandName, '\', '/', [rfReplaceAll]));

  Result := (CommandName <> string.Empty) and (Pos('|' + CommandName + '|', UNIX_BUILTINS) > 0);
end;

function TCustomTermManager.ClassifyLine(const ALine: string; out APayload: string): TTermInputKind;
var
  S, FirstLine, First, CommandToken, Second: string;
  P, I: integer;
  HasMultipleLines: boolean;
  PowerShellPrefixEntered: boolean;
begin
  APayload := string.Empty;
  FCommandShell := string.Empty;
  FCommandShellError := string.Empty;
  PowerShellPrefixEntered := FPowerShellPrefixEntered;
  FPowerShellPrefixEntered := False;
  S := Trim(ALine);
  if S = '' then
    Exit(tikEmpty);

  HasMultipleLines := (Pos(#10, S) > 0) or (Pos(#13, S) > 0);

  // Special case: bare "?" shows agent help, "? text" still routes to agent
  if FUsePrefixes and (S = '?') then
  begin
    APayload := S;
    Exit(tikBuiltin);
  end;

  // Prefixes force routing and are stripped from payload
  if FUsePrefixes then
  begin
    if S[1] = '!' then
    begin
      APayload := Trim(Copy(S, 2, MaxInt));
      Exit(tikCommand);
    end;

    if S[1] = '?' then
    begin
      APayload := Trim(Copy(S, 2, MaxInt));
      Exit(tikAgent);
    end;

    if S[1] in ['@', '%'] then
    begin
      FCommandShell := GetShellByPrefix(S[1]);
      if FCommandShell = string.Empty then
        FCommandShellError := Format(rsTermUnsupportedShellPrefix, [S[1]]);

      APayload := Trim(Copy(S, 2, MaxInt));
      Exit(tikCommand);
    end;

    // Route all lines starting with # to PowerShell
    if S[1] = '#' then
    begin
      FCommandShell := GetShellByPrefix('#');
      if FCommandShell = string.Empty then
        FCommandShellError := Format(rsTermUnsupportedShellPrefix, ['#']);

      // Strip # only when it was manually entered at the first position
      if (ALine <> string.Empty) and (ALine[1] = '#') and PowerShellPrefixEntered then
        APayload := Trim(Copy(ALine, 2, MaxInt))
      else
        APayload := S;

      Exit(tikCommand);
    end;
  end;

  APayload := S;

  // Classify using only the first line of a pasted block
  FirstLine := S;
  P := Pos(#10, FirstLine);
  if P = 0 then
    P := Pos(#13, FirstLine);

  if P > 0 then
    SetLength(FirstLine, P - 1);

  FirstLine := Trim(FirstLine);

  // Extract the first command token, including quoted executable paths
  if (FirstLine <> '') and (FirstLine[1] = '"') then
  begin
    P := Pos('"', Copy(FirstLine, 2, MaxInt));
    if P > 0 then
      First := Copy(FirstLine, 2, P - 1)
    else
      First := Copy(FirstLine, 2, MaxInt);
  end
  else
  begin
    P := 1;
    while (P <= Length(FirstLine)) and not (FirstLine[P] in [#9, ' ']) do
      Inc(P);
    First := Copy(FirstLine, 1, P - 1);
  end;

  First := LowerCase(First);

  // Support batch commands prefixed with @
  while (First <> '') and (First[1] = '@') do
    Delete(First, 1, 1);

  CommandToken := First;

  // Route chat and project removal to the application
  if First = 'remove' then
  begin
    P := 1;
    while (P <= Length(FirstLine)) and not (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    while (P <= Length(FirstLine)) and (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    I := P;
    while (P <= Length(FirstLine)) and not (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    Second := LowerCase(Copy(FirstLine, I, P - I));

    if (Second = 'chat') or (Second = 'project') or (Second = 'skill') then
      Exit(tikBuiltin);
  end;

  // Route unknown set/get properties to the shell
  if (First = 'set') or (First = 'get') then
  begin
    P := 1;

    while (P <= Length(FirstLine)) and not (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    while (P <= Length(FirstLine)) and (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    I := P;

    while (P <= Length(FirstLine)) and not (FirstLine[P] in [#9, ' ']) do
      Inc(P);

    Second := LowerCase(Copy(FirstLine, I, P - I));

    if (Second <> string.Empty) and (Second <> 'chat') and (Second <> 'chats') and (Second <> 'chatname') and
      (Second <> 'chatprompt') and (Second <> 'project') and (Second <> 'projectname') and (Second <> 'projects') and
      (Second <> 'projectprompt') and (Second <> 'skill') and (Second <> 'skills') and (Second <> 'language') and
      (Second <> 'languages') and (Second <> 'mode') and (Second <> 'plan') and (Copy(Second, 1, 5) <> 'term.') and
      not IsAgentProperty(Second) then
      Exit(tikCommand);
  end;

  // Application builtins must take precedence over shell commands
  if FBuiltinCommands.IndexOf(ExtractFileName(StringReplace(First, '\', '/', [rfReplaceAll]))) >= 0 then
    Exit(tikBuiltin);

  if IsCmdCommand(S) then
    Exit(tikCommand);

  if IsUnixCommand(FirstLine) then
    Exit(tikCommand);

  // Detect drive switches before extracting the executable name
  if (DetectShellFamily(FShellExec) in [sfCmd, sfPowerShell]) and (Length(First) >= 2) and (First[2] = ':') and
    (First[1] in ['a'..'z']) and ((Length(First) = 2) or ((Length(First) >= 3) and (First[3] = PathDelim))) and
    not IsExternalCommand(CommandToken) then
  begin
    if HasMultipleLines then
      Exit(tikCommand);

    APayload := S;
    Exit(tikBuiltin);
  end;

  First := ExtractFileName(StringReplace(First, '\', '/', [rfReplaceAll]));

  // Handle glued cd variants like cd.., cd\, cd/ the same way cmd.exe does
  if (Length(First) > 2) and (Copy(First, 1, 2) = 'cd') and ((First[3] = '.') or (First[3] = PathDelim)) then
  begin
    if HasMultipleLines then
      Exit(tikCommand);

    APayload := 'cd ' + Copy(S, 3, MaxInt);
    Exit(tikBuiltin);
  end;

  // Multi-line shell input must take precedence over external executables
  if HasMultipleLines and FSearchPath and IsExternalCommand(CommandToken) then
    Exit(tikCommand);

  if FSearchPath and IsExternalCommand(CommandToken) then
    Exit(tikCommand);

  // Validate the complete input, including multi-line PowerShell scripts
  if IsPowerShellCommand(S) then
    Exit(tikCommand);

  Result := tikAgent;
end;

procedure TCustomTermManager.HandleBuiltin(const ALine: string);
var
  Cmd, Arg, TargetPath, RemoveName, FormattedText: string;
  P, I: integer;
begin
  P := Pos(' ', ALine);
  if P > 0 then
  begin
    Cmd := LowerCase(Copy(ALine, 1, P - 1));
    Arg := Trim(Copy(ALine, P + 1, MaxInt));
  end
  else
  begin
    Cmd := LowerCase(ALine);
    Arg := '';
  end;

  if (Cmd = 'exit') or (Cmd = 'quit') then
    FRunning := False
  else if (Length(Cmd) >= 2) and (Cmd[2] = ':') and (Cmd[1] in ['a'..'z']) and ((Length(Cmd) = 2) or
    ((Length(Cmd) >= 3) and (Cmd[3] = PathDelim))) then
  begin
    // Drive switch "d:", "d:\", "d:\path" — go to the drive or subfolder
    if Length(Cmd) = 2 then
      TargetPath := UpCase(Cmd[1]) + ':\'
    else
      TargetPath := IncludeTrailingPathDelimiter(UpCase(Cmd[1]) + ':') + Copy(ALine, 4, MaxInt);
    TargetPath := ExpandFileName(TargetPath);
    if DirectoryExists(TargetPath) then
      SetPath(TargetPath)
    else
      DoOutput(Format(rsTermDirectoryNotFound, [ALine]) + LineEnding, True);
  end
  else if Cmd = 'cd' then
  begin
    // Strip /d flag that cmd.exe uses to also switch the drive
    if (Length(Arg) >= 3) and (LowerCase(Copy(Arg, 1, 3)) = '/d ') then
      Arg := Trim(Copy(Arg, 4, MaxInt));
    if Arg = '' then
      DoOutput(GetEffectivePath + LineEnding, False)
    else
    begin
      if Arg.IsPathAbsolute then
        TargetPath := Arg
      else
        TargetPath := IncludeTrailingPathDelimiter(GetEffectivePath) + Arg;
      TargetPath := ExpandFileName(TargetPath);
      if DirectoryExists(TargetPath) then
        SetPath(TargetPath)
      else
        DoOutput(Format(rsTermDirectoryNotFound, [Arg]) + LineEnding, True);
    end;
  end
  else if Cmd = 'pwd' then
    DoOutput(GetEffectivePath + LineEnding, False)
  else if (Cmd = 'cls') or (Cmd = 'clear') then
  begin
    if Assigned(FAgent) then
    begin
      // Clear the current chat without creating a new one
      FAgent.ClearHistory;
      FAgent.ResetUsage;
    end;

    ClearChatBuffers(False);
    ClearScreen;
  end
  else if Cmd = 'new' then
  begin
    if SameText(Copy(Arg, 1, 5), 'skill') and ((Length(Arg) = 5) or (Arg[6] in [#9, ' '])) then
    begin
      HandleSkillCommand('new', Trim(Copy(Arg, 6, MaxInt)));
      Exit;
    end;

    if SameText(Copy(Arg, 1, 7), 'project') and ((Length(Arg) = 7) or (Arg[8] in [#9, ' '])) then
    begin
      HandleProjectCommand('new', Trim(Copy(Arg, 8, MaxInt)));
      ClearChatBuffers;
      ClearScreen;
      Exit;
    end;

    if not Assigned(FAgent) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    if not Assigned(FAgent.NewChat(string.Empty)) then
      Exit;

    ClearChatBuffers;
    ClearScreen;
    ShowWelcomeBanner;
  end
  else if Cmd = 'remove' then
  begin
    if SameText(Copy(Arg, 1, 6), 'skill ') then
    begin
      HandleSkillCommand('remove', Trim(Copy(Arg, 7, MaxInt)));
      Exit;
    end
    else
    if SameText(Copy(Arg, 1, 5), 'chat ') then
    begin
      RemoveName := Trim(Copy(Arg, 6, MaxInt));

      // Strip surrounding quotes from the chat name
      if (Length(RemoveName) >= 2) and (RemoveName[1] = '"') and (RemoveName[Length(RemoveName)] = '"') then
        RemoveName := Copy(RemoveName, 2, Length(RemoveName) - 2);

      if RemoveName = string.Empty then
      begin
        DoOutput(rsTermRemoveChatUsage + LineEnding, True);
        Exit;
      end;

      if not Assigned(FAgent) then
      begin
        DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
        Exit;
      end;

      if not FAgent.DeleteChat(RemoveName) then
      begin
        DoOutput(Format(rsError + rsTermChatNotFound, [RemoveName]) + LineEnding, True);
        Exit;
      end;

      RestoreActiveChat;
      ShowWelcomeBanner;
      UpdateConsoleTitle;
      DoOutput(Format(rsTermChatDeleted, [RemoveName]) + LineEnding, False);
    end
    else if SameText(Copy(Arg, 1, 8), 'project ') then
    begin
      RemoveName := Trim(Copy(Arg, 9, MaxInt));

      // Strip surrounding quotes from the project name
      if (Length(RemoveName) >= 2) and (RemoveName[1] = '"') and (RemoveName[Length(RemoveName)] = '"') then
        RemoveName := Copy(RemoveName, 2, Length(RemoveName) - 2);

      HandleProjectCommand('removeproject', RemoveName);
    end
    else
      DoOutput(rsTermRemoveUsage + LineEnding, True);
  end
  else if Cmd = 'history' then
  begin
    for I := 0 to FHistory.Count - 1 do
      DoOutput(Format('%4d  %s%s', [I + 1, FHistory[I], LineEnding]), False);
  end
  else if (Cmd = 'help') or (Cmd = 'h') or (Cmd = '?') then
    HandleHelpCommand(Arg)
  else if Cmd = 'set' then
    HandleSetCommand(Arg)
  else if Cmd = 'get' then
    HandleGetCommand(Arg)
  else if Cmd = 'systemprompt' then
    HandleActualSystemPromptCommand
  else if (Cmd = 'config') or (Cmd = 'settings') then
  begin
    FormattedText := FormatAgentConfig(FAgent, Self, SameText(Arg, 'colors')) + LineEnding;

    // Preserve shell output capture
    if FCapturing and FShellHistory.Enabled then
      if Length(FCaptureOutput) < FShellHistory.MaxOutputBytes * 2 then
        FCaptureOutput := FCaptureOutput + FormattedText;

    ProcessMarkdownChunk(FormattedText, True);
  end
  else if Cmd = 'models' then
    HandleModelsCommand(Arg)
  else if Cmd = 'ollama' then
    HandleOllamaCommand(Arg)
  else if Cmd = 'skill' then
    HandleSkillCommand('command', Arg)
  else if Cmd = 'skills' then
    HandleSkillCommand('list', Arg)
  else if Cmd = 'version' then
  begin
    if Assigned(FOnCheckVersion) then
      FOnCheckVersion(Self)
    else
      DoOutput(FAppName + LineEnding, False);
  end
  else
    DoOutput(Format(rsTermUnknownBuiltin, [Cmd]) + LineEnding, True);
end;

procedure TCustomTermManager.HandleHelpCommand(const ASection: string);
var
  HelpText: string;
begin
  if Trim(ASection) = string.Empty then
    HelpText := FormatShortHelp
  else
  begin
    // Try detailed command documentation before section help
    HelpText := FormatDetailedHelp(ASection);

    if HelpText = string.Empty then
      HelpText := FormatHelpSection(ASection);
  end;

  ProcessMarkdownChunk(HelpText + LineEnding, True);
end;

procedure TCustomTermManager.HandleSetCommand(const AArg: string);
var
  P, Q: integer;
  PropName, PropValue, ErrMsg: string;
  ModeValue: TAgentMode;
begin
  if Trim(AArg) = '' then
  begin
    DoOutput(rsTermSetUsage + LineEnding, True);
    DoOutput(rsTermPropertyHelpHint + LineEnding, True);
    Exit;
  end;

  // Split property name and value at the first whitespace character
  P := 1;
  while (P <= Length(AArg)) and not (AArg[P] in [#9, #10, #13, ' ']) do
    Inc(P);

  if P <= Length(AArg) then
  begin
    PropName := Copy(AArg, 1, P - 1);
    PropValue := Copy(AArg, P + 1, MaxInt);

    // Preserve trailing spaces in terminal text templates
    if (LowerCase(Copy(PropName, 1, 5)) = 'term.') and (SameText(Copy(PropName, 6, MaxInt), 'prompt')) then
      PropValue := Trim(PropValue) + ' '
    else
      PropValue := Trim(PropValue);
  end
  else
  begin
    PropName := Trim(AArg);
    PropValue := string.Empty;
  end;

  if SameText(PropName, 'language') then
    PropName := 'term.language';

  if LowerCase(PropName) = 'skill' then
    HandleSkillCommand('set', PropValue)
  else if LowerCase(PropName) = 'project' then
    HandleProjectCommand('set', PropValue)
  else if LowerCase(PropName) = 'projectname' then
  begin
    // Strip surrounding quotes from the project name
    if (Length(PropValue) >= 2) and (PropValue[1] = '"') and (PropValue[Length(PropValue)] = '"') then
      PropValue := Copy(PropValue, 2, Length(PropValue) - 2);

    HandleProjectCommand('setname', PropValue);
  end
  else if LowerCase(PropName) = 'projectprompt' then
    HandleProjectCommand('setprompt', PropValue)
  else if LowerCase(PropName) = 'plan' then
    HandleSetPlan(PropValue)
  else if LowerCase(PropName) = 'mode' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    if not TryStrToAgentMode(PropValue, ModeValue) then
    begin
      DoOutput(rsTermSetModeUsage + LineEnding, True);
      Exit;
    end;

    FAgent.Mode := ModeValue;
    DoOutput('mode = ' + AgentModeToString(FAgent.Mode) + LineEnding, False);
  end
  else if LowerCase(PropName) = 'chat' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    // Handle chat archive state
    if SameText(Copy(PropValue, 1, 8), 'archive ') or SameText(PropValue, 'archive') then
    begin
      PropValue := Trim(Copy(PropValue, 9, MaxInt));

      if (PropValue <> string.Empty) and (PropValue <> '0') and (PropValue <> '1') then
      begin
        DoOutput(rsTermSetChatUsage + LineEnding, True);
        Exit;
      end;

      FAgent.ActiveChat.Archive := (PropValue <> '0');
      FAgent.ActiveChat.MarkSessionActive;
      FAgent.SaveProjectData;
      DoOutput('chat archive = ' + IntToStr(Ord(FAgent.ActiveChat.Archive)) + LineEnding, False);
      Exit;
    end;

    if PropValue = string.Empty then
    begin
      DoOutput(rsTermSetChatUsage + LineEnding, True);
      Exit;
    end;

    // Strip surrounding quotes from the chat name
    if (Length(PropValue) >= 2) and (PropValue[1] = '"') and (PropValue[Length(PropValue)] = '"') then
      PropValue := Copy(PropValue, 2, Length(PropValue) - 2);

    P := -1;
    for Q := 0 to FAgent.ChatCount - 1 do
      if SameText(FAgent.Chats[Q].Name, PropValue) then
      begin
        P := Q;
        Break;
      end;

    if P < 0 then
    begin
      DoOutput(Format(rsError + rsTermChatNotFound, [PropValue]) + LineEnding, True);
      Exit;
    end;

    if FAgent.Chats[P] <> FAgent.ActiveChat then
    begin
      Q := 0;
      while (Q < FAgent.ChatCount) and (FAgent.Chats[Q] <> FAgent.ActiveChat) do
        Inc(Q);

      if (Q >= FAgent.ChatCount) then
      begin
        DoOutput(rsError + rsTermChatSwitchFailed + LineEnding, True);
        Exit;
      end;

      // Report the switch in the current chat before changing it
      DoOutput('chat = ' + FAgent.Chats[P].Name + LineEnding, False);

      if not SwitchActiveChat(P - Q, True) then
      begin
        DoOutput(rsError + rsTermChatSwitchFailed + LineEnding, True);
        Exit;
      end;
    end;
  end
  else if LowerCase(PropName) = 'chatname' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    // Strip surrounding quotes from the chat name
    if (Length(PropValue) >= 2) and (PropValue[1] = '"') and (PropValue[Length(PropValue)] = '"') then
      PropValue := Copy(PropValue, 2, Length(PropValue) - 2);

    if PropValue = string.Empty then
    begin
      DoOutput(rsTermSetChatNameUsage + LineEnding, True);
      Exit;
    end;

    FAgent.ActiveChat.Name := PropValue;
    DoOutput('chatname = ' + PropValue + LineEnding, False);
  end
  else if LowerCase(PropName) = 'chatprompt' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    // Strip surrounding quotes to allow clearing the prompt
    if (Length(PropValue) >= 2) and (PropValue[1] = '"') and (PropValue[Length(PropValue)] = '"') then
      PropValue := Copy(PropValue, 2, Length(PropValue) - 2);

    FAgent.ActiveChat.ChatPrompt := PropValue;
    DoOutput('chatprompt = ' + PropValue + LineEnding, False);
  end
  // term.* properties are handled locally, everything else goes to the agent
  else if LowerCase(Copy(PropName, 1, 5)) = 'term.' then
  begin
    if SetTermProperty(Self, Copy(PropName, 6, MaxInt), PropValue, ErrMsg) then
    begin
      DoSettingsChanged;
      DoOutput('term.' + Copy(PropName, 6, MaxInt) + ' = ' + PropValue + LineEnding, False);
    end
    else
      DoOutput(rsError + ErrMsg + LineEnding, True);
  end
  else if SetAgentProperty(FAgent, PropName, PropValue, ErrMsg) then
  begin
    if Assigned(FAgent) then
      FAgent.DoSettingsChanged;
    DoOutput(PropName + ' = ' + PropValue + LineEnding, False);
  end
  else
    DoOutput(rsError + ErrMsg + LineEnding, True);
end;

procedure TCustomTermManager.HandleSetPlan(const AFirstLine: string);
var
  Lines: TStringList;
  PlanObj, StepObj, SubstepObj: TJSONObject;
  Steps, Substeps: TJSONArray;
  SubstepsData: TJSONData;
  Line, Text, Status: string;
  Title, Description: string;
  Indent, I: integer;

// Splits a plan line into an optional title and description
  procedure ParsePlanText(const AText: string; out ATitle, ADescription: string);
  var
    Value: string;
    P, I: integer;
  begin
    Value := Trim(AText);

    // Remove common list markers
    if (Length(Value) >= 2) and ((Value[1] = '-') or (Value[1] = '*')) and (Value[2] = ' ') then
      Delete(Value, 1, 2)
    else
    begin
      I := 1;
      while (I <= Length(Value)) and (Value[I] in ['0'..'9']) do
        Inc(I);

      if (I > 1) and (I < Length(Value)) and ((Value[I] = '.') or (Value[I] = ')')) and (Value[I + 1] = ' ') then
        Delete(Value, 1, I + 1);
    end;

    // Split explicit title and description separators
    P := Pos(' - ', Value);
    if P = 0 then
      P := Pos(': ', Value);

    if P > 0 then
    begin
      ATitle := Trim(Copy(Value, 1, P - 1));
      ADescription := Trim(Copy(Value, P + 2, MaxInt));
    end
    else
    begin
      ATitle := string.Empty;
      ADescription := Value;
    end;
  end;

begin
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
  begin
    DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
    Exit;
  end;

  // An empty plan argument clears the current plan
  if Trim(AFirstLine) = string.Empty then
  begin
    FAgent.ActiveChat.Plan.Clear;
    DoOutput(rsTermPlanCleared + LineEnding, False);
    Exit;
  end;

  Lines := TStringList.Create;
  PlanObj := nil;
  try
    // Parse all plan items directly from the command argument
    Lines.Text := AFirstLine;

    PlanObj := TJSONObject.Create;
    Steps := TJSONArray.Create;

    PlanObj.Add('goal', 'Manual execution plan');
    PlanObj.Add('status', 'executing');
    PlanObj.Add('current_step', 0);
    PlanObj.Add('current_substep', -1);
    PlanObj.Add('steps', Steps);

    StepObj := nil;
    Substeps := nil;

    // Convert input lines into plan steps and substeps
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      Indent := 0;

      while (Indent < Length(Line)) and (Line[Indent + 1] = ' ') do
        Inc(Indent);

      if (Indent <> 0) and (Indent <> 2) then
      begin
        DoOutput(rsError + rsTermPlanIndentError + LineEnding, True);
        Exit;
      end;

      if (Indent < Length(Line)) and (Line[Indent + 1] = #9) then
      begin
        DoOutput(rsError + rsTermPlanTabsError + LineEnding, True);
        Exit;
      end;

      Text := Trim(Copy(Line, Indent + 1, MaxInt));
      if Text = string.Empty then
        Continue;

      if Indent = 2 then
      begin
        if not Assigned(StepObj) then
        begin
          DoOutput(rsError + rsTermPlanSubstepParentError + LineEnding, True);
          Exit;
        end;

        if not Assigned(Substeps) then
        begin
          Substeps := TJSONArray.Create;
          StepObj.Add('substeps', Substeps);
        end;

        if Substeps.Count >= 100 then
        begin
          DoOutput(rsError + rsTermPlanSubstepLimitError + LineEnding, True);
          Exit;
        end;

        ParsePlanText(Text, Title, Description);

        SubstepObj := TJSONObject.Create;
        SubstepObj.Add('id', 'manual_substep_' + IntToStr(Steps.Count) + '_' + IntToStr(Substeps.Count + 1));
        SubstepObj.Add('title', Title);
        SubstepObj.Add('description', Description);

        if (Steps.Count = 1) and (Substeps.Count = 0) then
          Status := 'in_progress'
        else
          Status := 'pending';

        SubstepObj.Add('status', Status);
        SubstepObj.Add('result', string.Empty);
        Substeps.Add(SubstepObj);
      end
      else
      begin
        if Steps.Count >= 100 then
        begin
          DoOutput(rsError + rsTermPlanStepLimitError + LineEnding, True);
          Exit;
        end;

        ParsePlanText(Text, Title, Description);

        StepObj := TJSONObject.Create;
        StepObj.Add('id', 'manual_step_' + IntToStr(Steps.Count + 1));
        StepObj.Add('title', Title);
        StepObj.Add('description', Description);

        if Steps.Count = 0 then
          Status := 'in_progress'
        else
          Status := 'pending';

        StepObj.Add('status', Status);
        StepObj.Add('result', string.Empty);
        Steps.Add(StepObj);

        Substeps := nil;
      end;
    end;

    if Steps.Count = 0 then
    begin
      DoOutput(rsError + rsTermPlanEmptyError + LineEnding, True);
      Exit;
    end;

    // Activate the first substep when the first step is a group
    SubstepsData := TJSONObject(Steps.Items[0]).Find('substeps');
    if SubstepsData is TJSONArray then
      PlanObj.Integers['current_substep'] := 0;

    if not FAgent.ActiveChat.Plan.LoadFromJSON(PlanObj.AsJSON) then
    begin
      DoOutput(rsError + rsTermPlanSaveError + LineEnding, True);
      Exit;
    end;

    // Manual plans always start in planning mode from the first task
    FAgent.Mode := amPlan;

    HandleAgentPlan(Self, 'submit_plan', FAgent.ActiveChat.Plan.ToJSON, string.Empty, False);
    DoOutput(rsTermPlanCreated + LineEnding, False);
  finally
    PlanObj.Free;
    Lines.Free;
  end;
end;

procedure TCustomTermManager.HandleGetCommand(const AArg: string);
var
  Value, ErrMsg: string;
  P: integer;
  ArchivedHeader, RegularChatsFound: boolean;
begin
  if Trim(AArg) = '' then
  begin
    DoOutput(rsTermGetUsage + LineEnding, True);
    DoOutput(rsTermPropertyHelpHint + LineEnding, True);
    Exit;
  end;

  // Handle language aliases
  if SameText(Trim(AArg), 'language') or SameText(Trim(AArg), 'languages') then
  begin
    HandleGetCommand('term.language');
    Exit;
  end;

  if (LowerCase(Trim(AArg)) = 'project') or (LowerCase(Trim(AArg)) = 'projects') then
  begin
    HandleProjectCommand('get', string.Empty);
    Exit;
  end;

  if LowerCase(Trim(AArg)) = 'projectprompt' then
  begin
    HandleProjectCommand('getprompt', string.Empty);
    Exit;
  end;

  if SameText(Trim(AArg), 'skill') or SameText(Trim(AArg), 'skills') then
  begin
    HandleSkillCommand('list', string.Empty);
    Exit;
  end;

  if SameText(Copy(Trim(AArg), 1, 6), 'skill ') then
  begin
    HandleSkillCommand('get', Trim(Copy(Trim(AArg), 7, MaxInt)));
    Exit;
  end;

  if LowerCase(Trim(AArg)) = 'mode' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    DoOutput('mode = ' + AgentModeToString(FAgent.Mode) + LineEnding, False);
    Exit;
  end;

  if LowerCase(Trim(AArg)) = 'plan' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    if FAgent.ActiveChat.Plan.IsEmpty then
      DoOutput(rsTermNoPlan + LineEnding, False)
    else
      HandleAgentPlan(Self, 'get_plan', FAgent.ActiveChat.Plan.ToJSON, string.Empty, False);

    Exit;
  end;

  if (LowerCase(Trim(AArg)) = 'chat') or (LowerCase(Trim(AArg)) = 'chats') then
  begin
    if not Assigned(FAgent) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    if FAgent.ChatCount = 0 then
    begin
      DoOutput(rsTermNoChats + LineEnding, False);
      Exit;
    end;

    DoOutput(rsTermChatsHeader + LineEnding, False);

    // Display regular chats first
    RegularChatsFound := False;
    for P := 0 to FAgent.ChatCount - 1 do
    begin
      if FAgent.Chats[P].Archive then
        Continue;

      RegularChatsFound := True;

      if FAgent.Chats[P] = FAgent.ActiveChat then
        Value := '* '
      else
        Value := '  ';

      DoOutput(Value + FAgent.Chats[P].Name + LineEnding, False);
    end;

    if not RegularChatsFound then
      DoOutput('  -' + LineEnding, False);

    // Display archived chats separately
    ArchivedHeader := False;
    for P := 0 to FAgent.ChatCount - 1 do
    begin
      if not FAgent.Chats[P].Archive then
        Continue;

      if not ArchivedHeader then
      begin
        DoOutput(rsTermChatsArchiveHeader + ': ' + LineEnding, False);
        ArchivedHeader := True;
      end;

      if FAgent.Chats[P] = FAgent.ActiveChat then
        Value := '* '
      else
        Value := '  ';

      DoOutput(Value + FAgent.Chats[P].Name + LineEnding, False);
    end;
    Exit;
  end;

  if LowerCase(Trim(AArg)) = 'chatname' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    DoOutput('chatname = ' + FAgent.ActiveChat.Name + LineEnding, False);
    Exit;
  end;

  if LowerCase(Trim(AArg)) = 'chatprompt' then
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    begin
      DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
      Exit;
    end;

    DoOutput('chatprompt = ' + FAgent.ActiveChat.ChatPrompt + LineEnding, False);
    Exit;
  end;

  // term.* properties are handled locally, everything else goes to the agent
  if LowerCase(Copy(Trim(AArg), 1, 5)) = 'term.' then
  begin
    if not GetTermProperty(Self, Copy(Trim(AArg), 6, MaxInt), Value, ErrMsg) then
    begin
      DoOutput(rsError + ErrMsg + LineEnding, True);
      Exit;
    end;
    if SameText(Copy(Trim(AArg), 6, MaxInt), 'color') then
      ProcessMarkdownChunk(Value + LineEnding, True)
    else
    if SameText(Copy(Trim(AArg), 6, 5), 'color') then
    begin
      if Trim(Copy(Trim(AArg), 11, MaxInt)) = string.Empty then
        DoOutput(Value, False)
      else
        DoOutput('term.' + Copy(Trim(AArg), 6, MaxInt) + ' = ' + Value + LineEnding, False);
    end
    else
    begin
      if SameText(Copy(Trim(AArg), 6, MaxInt), 'language') then
      begin
        Value := Value + ' (';

        for P := 0 to Languages.Count - 1 do
        begin
          if P > 0 then
            Value := Value + ', ';

          Value := Value + Languages[P];
        end;

        Value := Value + ')';
      end;

      DoOutput('term.' + Copy(Trim(AArg), 6, MaxInt) + ' = ' + Value + LineEnding, False);
    end;
    Exit;
  end;
  if not GetAgentProperty(FAgent, Trim(AArg), Value, ErrMsg) then
  begin
    DoOutput(rsError + ErrMsg + LineEnding, True);
    Exit;
  end;
  DoOutput(AArg + ' = ' + Value + LineEnding, False);
end;

procedure TCustomTermManager.HandleActualSystemPromptCommand;
var
  SupportsTools: boolean;
  SendTools: boolean;
  ErrMsg: string;
begin
  if not Assigned(FAgent) then
  begin
    DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
    Exit;
  end;

  // Match the tool availability check used by the agent request
  SupportsTools := FAgent.ModelSupportsTools(ErrMsg);
  SendTools := SupportsTools and (FAgent.EnabledTools <> []);

  DoOutput(FAgent.BuildSystemPrompt(SendTools) + LineEnding, False);
end;

procedure TCustomTermManager.HandleProjectCommand(const AAction, AValue: string);
var
  S: string;
  Allow: boolean;
begin
  if not Assigned(FAgent) then
  begin
    DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
    Exit;
  end;

  S := string.Empty;
  Allow := True;
  FAgent.HandleProjectCommand(AAction, AValue, S, Allow);

  // Restore terminal state after switching or removing a project
  if Allow and (SameText(AAction, 'set') or SameText(AAction, 'removeproject')) then
  begin
    RestoreActiveChat;
    ShowWelcomeBanner;
    UpdateConsoleTitle;
  end
  else if Allow and SameText(AAction, 'setname') then
    UpdateConsoleTitle;

  if S <> string.Empty then
    DoOutput(S + LineEnding, not Allow);
end;

procedure TCustomTermManager.HandleSkillCommand(const AAction, AValue: string);
var
  AName, Rest, SubCommand, ErrorMsg: string;
  Content, ResultText, FileName: string;
  MetaLine, SkillName, Description, Body: string;
  Lines, BodyLines: TStringList;
  P, Q, NamePos, DescriptionPos, ClosePos, I: integer;
  HasHeader, HasName, HasDescription: boolean;
begin
  if not Assigned(FAgent) then
  begin
    DoOutput(rsError + rsTermAgentNotAttached + LineEnding, True);
    Exit;
  end;

  if AAction = 'list' then
  begin
    Content := FAgent.BuildSkillsCatalog;

    if Content = string.Empty then
      DoOutput(rsTermNoInstalledSkills + LineEnding, False)
    else
      ProcessMarkdownChunk(rsTermAvailableSkills + LineEnding + Content, True);

    Exit;
  end;

  if AAction = 'new' then
  begin
    Rest := TrimLeft(AValue);
    P := 1;

    // Find the first whitespace character separating the name and content
    while (P <= Length(Rest)) and not (Rest[P] in [' ', #9, #10, #13]) do
      Inc(P);

    if P > Length(Rest) then
    begin
      DoOutput(rsTermNewSkillUsage + LineEnding, True);
      Exit;
    end;

    AName := Copy(Rest, 1, P - 1);
    Content := TrimLeft(Copy(Rest, P + 1, MaxInt));

    if (AName = string.Empty) or (Trim(Content) = string.Empty) then
    begin
      DoOutput(rsTermNewSkillUsage + LineEnding, True);
      Exit;
    end;

    if (AName = string.Empty) or (Trim(Content) = string.Empty) then
    begin
      DoOutput(rsTermNewSkillUsage + LineEnding, True);
      Exit;
    end;

    // Check for a file only when the input contains no line breaks
    if (Pos(#10, Content) = 0) and (Pos(#13, Content) = 0) then
    begin
      FileName := Trim(Content);

      if (Length(FileName) >= 2) and (FileName[1] = '"') and (FileName[Length(FileName)] = '"') then
        FileName := Copy(FileName, 2, Length(FileName) - 2);

      if FileExists(FileName) then
        Content := ReadSmallTextFile(FileName);
    end;

    if Trim(Content) = string.Empty then
    begin
      DoOutput(rsError + rsTermSkillContentEmpty + LineEnding, True);
      Exit;
    end;

    Lines := TStringList.Create;
    BodyLines := TStringList.Create;
    try
      Lines.Text := Content;

      if Lines.Count = 0 then
      begin
        DoOutput(rsError + rsTermSkillContentEmpty + LineEnding, True);
        Exit;
      end;

      SkillName := AName;
      Description := string.Empty;
      HasName := False;
      HasDescription := False;
      HasHeader := Trim(Lines[0]) = '---';
      ClosePos := -1;

      if HasHeader then
      begin
        // Find the closing YAML delimiter
        for I := 1 to Lines.Count - 1 do
          if Trim(Lines[I]) = '---' then
          begin
            ClosePos := I;
            Break;
          end;

        if ClosePos < 0 then
        begin
          DoOutput(rsError + rsTermSkillYamlHeaderNotClosed + LineEnding, True);
          Exit;
        end;

        // Read existing metadata
        for I := 1 to ClosePos - 1 do
        begin
          MetaLine := Trim(Lines[I]);

          if Pos('name:', LowerCase(MetaLine)) = 1 then
          begin
            SkillName := Trim(Copy(MetaLine, 6, MaxInt));
            HasName := SkillName <> string.Empty;
          end
          else if Pos('description:', LowerCase(MetaLine)) = 1 then
          begin
            Description := Trim(Copy(MetaLine, 13, MaxInt));
            HasDescription := Description <> string.Empty;
          end;
        end;

        // Insert missing metadata before the closing delimiter
        if not HasDescription then
        begin
          if ClosePos + 1 < Lines.Count then
            Description := Trim(Lines[ClosePos + 1]);

          if Description = string.Empty then
            Description := AName;

          Lines.Insert(ClosePos, 'description: ' + Description);
        end;

        if not HasName then
          Lines.Insert(ClosePos, 'name: ' + AName);

        Content := Lines.Text;
      end
      else
      begin
        MetaLine := Lines[0];
        NamePos := Pos('name:', LowerCase(MetaLine));
        DescriptionPos := Pos('description:', LowerCase(MetaLine));

        // Read optional name metadata
        if NamePos > 0 then
        begin
          P := NamePos + 5;
          Q := Length(MetaLine) + 1;

          if DescriptionPos > NamePos then
            Q := DescriptionPos;

          while (P < Q) and (MetaLine[P] <= ' ') do
            Inc(P);

          // Extract the name up to the first whitespace
          P := P;
          while (P < Q) and (MetaLine[P] > ' ') do
            Inc(P);

          SkillName := Trim(Copy(MetaLine, NamePos + 5, P - (NamePos + 5)));

          // Use the remaining text as description when no explicit description exists
          if (DescriptionPos = 0) and (P < Q) then
            Description := Trim(Copy(MetaLine, P, Q - P));
        end;

        // Read optional description metadata
        if DescriptionPos > 0 then
        begin
          P := DescriptionPos + 12;
          Q := Length(MetaLine) + 1;

          if NamePos > DescriptionPos then
            Q := NamePos;

          while (P < Q) and (MetaLine[P] <= ' ') do
            Inc(P);

          Description := Trim(Copy(MetaLine, P, Q - P));
        end;

        // Use the first text line as the description when it was not supplied
        if Description = string.Empty then
        begin
          if (NamePos = 0) and (DescriptionPos = 0) then
            Description := Trim(MetaLine)
          else if Lines.Count > 1 then
            Description := Trim(Lines[1])
          else
            Description := AName;
        end;

        // Preserve the instruction body without its metadata line
        if (NamePos > 0) and (DescriptionPos = 0) and (Description = Trim(MetaLine)) and (Lines.Count > 1) then
          P := 2
        else
          P := 1;

        for I := P to Lines.Count - 1 do
          BodyLines.Add(Lines[I]);

        Body := BodyLines.Text;

        Content := '---' + LineEnding + 'name: ' + SkillName + LineEnding + 'description: ' + Description +
          LineEnding + '---' + LineEnding;

        if Body <> string.Empty then
          Content := Content + Body;
      end;

      if not FAgent.CreateSkill(AName, ErrorMsg) then
      begin
        DoOutput(rsError + ErrorMsg + LineEnding, True);
        Exit;
      end;

      if not FAgent.SetSkill(AName, Content, ErrorMsg) then
      begin
        FAgent.RemoveSkill(AName, Rest);
        DoOutput(rsError + ErrorMsg + LineEnding, True);
        Exit;
      end;
    finally
      BodyLines.Free;
      Lines.Free;
    end;

    DoOutput(Format(rsTermSkillCreated, [AName]) + LineEnding, False);
    Exit;
  end;

  if AAction = 'remove' then
  begin
    AName := Trim(AValue);

    if AName = string.Empty then
    begin
      DoOutput(rsTermRemoveSkillUsage + LineEnding, True);
      Exit;
    end;

    if not FAgent.RemoveSkill(AName, ErrorMsg) then
    begin
      DoOutput(rsError + ErrorMsg + LineEnding, True);
      Exit;
    end;

    DoOutput(Format(rsTermSkillRemoved, [AName]) + LineEnding, False);
    Exit;
  end;

  if AAction = 'get' then
  begin
    AName := Trim(AValue);

    if AName = string.Empty then
    begin
      HandleSkillCommand('list', string.Empty);
      Exit;
    end;

    if not FAgent.GetSkill(AName, string.Empty, Content, ErrorMsg) then
    begin
      DoOutput(rsError + ErrorMsg + LineEnding, True);
      Exit;
    end;

    ProcessMarkdownChunk(Content + LineEnding, True);
    Exit;
  end;

  if AAction = 'set' then
  begin
    P := Pos(' ', Trim(AValue));

    if P <= 0 then
    begin
      DoOutput(rsTermSetSkillUsage + LineEnding, True);
      Exit;
    end;

    AName := Copy(Trim(AValue), 1, P - 1);
    Rest := Trim(Copy(Trim(AValue), P + 1, MaxInt));

    if LowerCase(Copy(Rest, 1, 5)) <> 'from ' then
    begin
      DoOutput(rsTermSetSkillUsage + LineEnding, True);
      Exit;
    end;

    FileName := Trim(Copy(Rest, 6, MaxInt));

    if (Length(FileName) >= 2) and (FileName[1] = '"') and (FileName[Length(FileName)] = '"') then
      FileName := Copy(FileName, 2, Length(FileName) - 2);

    if not FileExists(FileName) then
    begin
      DoOutput(Format(rsError + rsTermFileNotFound, [FileName]) + LineEnding, True);
      Exit;
    end;

    Content := ReadSmallTextFile(FileName);

    if not FAgent.SetSkill(AName, Content, ErrorMsg) then
    begin
      DoOutput(rsError + ErrorMsg + LineEnding, True);
      Exit;
    end;

    DoOutput(Format(rsTermSkillUpdated, [AName]) + LineEnding, False);
    Exit;
  end;

  if AAction = 'command' then
  begin
    P := Pos(' ', Trim(AValue));

    if P > 0 then
    begin
      SubCommand := LowerCase(Copy(Trim(AValue), 1, P - 1));
      Rest := Trim(Copy(Trim(AValue), P + 1, MaxInt));
    end
    else
    begin
      SubCommand := LowerCase(Trim(AValue));
      Rest := string.Empty;
    end;

    if (SubCommand = string.Empty) or (SubCommand = 'list') then
      HandleSkillCommand('list', string.Empty)
    else if SubCommand = 'show' then
      HandleSkillCommand('get', Rest)
    else if SubCommand = 'new' then
      HandleSkillCommand('new', Rest)
    else if SubCommand = 'remove' then
      HandleSkillCommand('remove', Rest)
    else if SubCommand = 'set' then
      HandleSkillCommand('set', Rest)
    else if SubCommand = 'search' then
    begin
      ResultText := FAgent.SearchSkills(Rest, ErrorMsg);

      if ErrorMsg <> string.Empty then
        DoOutput(rsError + ErrorMsg + LineEnding, True)
      else
        ProcessMarkdownChunk(FormatSkillSearchResults(Rest, ResultText) + LineEnding, True);
    end
    else if SubCommand = 'fetch' then
    begin
      ResultText := FAgent.FetchSkill(Rest, ErrorMsg);

      if ErrorMsg <> string.Empty then
        DoOutput(rsError + ErrorMsg + LineEnding, True)
      else
        ProcessMarkdownChunk(FormatSkillFetchResult(ResultText) + LineEnding, True);
    end
    else
      DoOutput(rsTermSkillCommandUsage + LineEnding, True);
  end;
end;

function TCustomTermManager.FormatSkillSearchResults(const AQuery, AJson: string): string;
var
  Data, SkillsData: TJSONData;
  Skills: TJSONArray;
  Item: TJSONObject;
  ID, AName, Source, Description: string;
  I, Installs: integer;
begin
  Result := AJson;
  Data := nil;

  try
    Data := GetJSON(AJson);

    if not (Data is TJSONObject) then
      Exit;

    SkillsData := TJSONObject(Data).Find('skills');

    if not (SkillsData is TJSONArray) then
      Exit;

    Skills := TJSONArray(SkillsData);

    Result := rsTermSkillSearchHeader + LineEnding;
    Result := Result + Format(rsTermSkillSearchQuery, [AQuery]) + LineEnding;
    Result := Result + Format(rsTermSkillSearchFound, [Skills.Count]) + LineEnding;

    if Skills.Count = 0 then
    begin
      Result := Result + LineEnding + rsTermSkillSearchEmpty;
      Exit;
    end;

    for I := 0 to Skills.Count - 1 do
    begin
      if not (Skills.Items[I] is TJSONObject) then
        Continue;

      Item := TJSONObject(Skills.Items[I]);

      ID := Item.Get('id', string.Empty);
      AName := Item.Get('name', string.Empty);

      if AName = string.Empty then
        AName := Item.Get('skillId', ID);

      Source := Item.Get('source', string.Empty);
      Description := Trim(Item.Get('description', string.Empty));
      Installs := Item.Get('installs', 0);

      Result := Result + LineEnding + '---' + LineEnding;
      Result := Result + '### ' + IntToStr(I + 1) + '. ' + AName + LineEnding;

      if ID <> string.Empty then
        Result := Result + Format(rsTermSkillSearchId, [ID]) + LineEnding;

      if Source <> string.Empty then
        Result := Result + Format(rsTermSkillSearchSource, [Source]) + LineEnding;

      Result := Result + Format(rsTermSkillSearchInstalls, [Installs]) + LineEnding;

      if Description <> string.Empty then
        Result := Result + LineEnding + Description + LineEnding;
    end;
  except
    Result := AJson;
  end;

  Data.Free;
end;

function TCustomTermManager.FormatSkillFetchResult(const AJson: string): string;
var
  Data: TJSONData;
  Item: TJSONObject;
  ID, AName, APath: string;
begin
  Result := AJson;
  Data := nil;

  try
    Data := GetJSON(AJson);

    if not (Data is TJSONObject) then
      Exit;

    Item := TJSONObject(Data);

    if not Item.Get('ok', False) then
      Exit;

    ID := Item.Get('id', string.Empty);
    AName := Item.Get('name', string.Empty);
    APath := Item.Get('path', string.Empty);

    Result := '**Skill installed successfully**' + LineEnding;

    if AName <> string.Empty then
      Result := Result + '- **Name:** ' + AName + LineEnding;

    if ID <> string.Empty then
      Result := Result + '- **ID:** `' + ID + '`' + LineEnding;

    if APath <> string.Empty then
      Result := Result + '- **Path:** `' + APath + '`';
  except
    Result := AJson;
  end;

  Data.Free;
end;

function TCustomTermManager.ReadSmallTextFile(const APath: string): string;
var
  Stream: TFileStream;
  Buf: rawbytestring = '';
  ReadCount: int64;
begin
  Result := string.Empty;

  if not FileExists(APath) then
    Exit;

  Stream := TFileStream.Create(APath, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Buf, Stream.Size);

    if Length(Buf) > 0 then
    begin
      ReadCount := Stream.Read(Buf[1], Length(Buf));
      SetLength(Buf, ReadCount);
      Result := string(UTF8Decode(Buf));
    end;
  finally
    Stream.Free;
  end;
end;

function TCustomTermManager.WaitOllamaOp(ATimeoutMs: integer): boolean;
var
  StartTick: QWord;
begin
  StartTick := GetTickCount64;
  while not FOllamaOpDone do
  begin
    CheckSynchronize(50);
    if GetTickCount64 - StartTick >= QWord(ATimeoutMs) then
      Exit(False);
  end;
  Result := True;
end;

procedure TCustomTermManager.HandleOllamaModelsRefreshed(Sender: TObject; const OldModels, NewModels: TStringList);
begin
  // Done when the awaited model is present or when no specific model was set
  if FOllamaWaitModel = '' then
    FOllamaOpDone := True
  else if NewModels.IndexOf(FOllamaWaitModel) >= 0 then
    FOllamaOpDone := True;
end;

procedure TCustomTermManager.HandleOllamaConnected(Sender: TObject);
begin
  FOllamaOpDone := True;
end;

procedure TCustomTermManager.HandleOllamaError(Sender: TObject; Kind: TOllamaErrorKind; const ModelName, Msg: string);
begin
  if Kind = oekNone then
    Exit;
  FOllamaOpKind := Kind;
  FOllamaOpError := Msg;
  FOllamaOpDone := True;
end;

procedure TCustomTermManager.HandleOllamaPullProgress(Sender: TObject; const ModelName, Status: string;
  Completed, Total: int64; Percent: integer);
var
  Stage: string;
  LayerName: string;
  ProgressLine: string;
begin
  // Display a new stage only when the server reports a status change
  if (Status <> string.Empty) and (Status <> FOllamaPullStatus) then
  begin
    FOllamaPullStatus := Status;
    FOllamaPullLastStep := -1;

    // Finish the previous progress line before displaying the next stage
    if FOllamaPullLineLength > 0 then
    begin
      DoOutput(LineEnding, False);
      FOllamaPullLineLength := 0;
    end;

    if Status = 'pulling manifest' then
      Stage := 'Preparing model manifest'
    else if Pos('pulling ', Status) = 1 then
    begin
      LayerName := Copy(Status, 9, Length(Status));
      if Length(LayerName) > 12 then
        LayerName := Copy(LayerName, 1, 12);
      Stage := 'Downloading layer ' + LayerName;
    end
    else if Status = 'verifying sha256 digest' then
      Stage := 'Verifying SHA256 digest'
    else if Status = 'writing manifest' then
      Stage := 'Writing manifest'
    else if Status = 'removing any unused layers' then
      Stage := 'Removing unused layers'
    else
      Stage := Status;

    DoOutput(LineEnding + '  ' + Stage + LineEnding, False);
  end;

  if Percent < 0 then
    Exit;

  FOllamaPullPct := Percent;

  // Update the current progress line without adding new lines
  if (Percent <> FOllamaPullLastStep) or (Percent = 100) then
  begin
    FOllamaPullLastStep := Percent;

    if Total > 0 then
      ProgressLine := Format('    %s / %s (%d%%)', [BytesToHumanText(Completed), BytesToHumanText(Total), Percent])
    else
      ProgressLine := Format('    %d%%', [Percent]);

    // Clear characters left over from the previous update
    if Length(ProgressLine) < FOllamaPullLineLength then
      ProgressLine := ProgressLine + StringOfChar(' ', FOllamaPullLineLength - Length(ProgressLine))
    else
      FOllamaPullLineLength := Length(ProgressLine);

    DoOutput(#13 + ProgressLine, False);
  end;
end;

procedure TCustomTermManager.HandleOllamaCommand(const AArg: string);
var
  Parts: TStringList;
  Sub: string;
  Value: integer;
begin
  if not Assigned(FAgent) then
  begin
    DoOutput(rsError + rsTermNoAgentAttached + LineEnding, True);
    Exit;
  end;
  if not Assigned(FAgent.OllamaManager) then
  begin
    DoOutput(rsError + rsTermAgentManagerMissing + LineEnding, True);
    Exit;
  end;
  if Trim(AArg) = '' then
  begin
    ProcessMarkdownChunk(FormatOllamaHelp, True);
    Exit;
  end;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := Trim(AArg);
    if Parts.Count = 0 then
    begin
      ProcessMarkdownChunk(FormatOllamaHelp, True);
      Exit;
    end;
    Sub := LowerCase(Parts[0]);
    if (Sub = 'list') or (Sub = 'ls') then
      HandleOllamaList
    else if Sub = 'ps' then
      HandleOllamaPs
    else if Sub = 'show' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaShowUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaShow(Parts[1]);
    end
    else if Sub = 'test' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaTestUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaTest(Parts[1]);
    end
    else if Sub = 'pull' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaPullUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaPull(Parts[1]);
    end
    else if (Sub = 'rm') or (Sub = 'delete') then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaRemoveUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaRm(Parts[1]);
    end
    else if Sub = 'stop' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaStopUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaStop(Parts[1]);
    end
    else if Sub = 'load' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaLoadUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaLoad(Parts[1]);
    end
    else if Sub = 'unload' then
    begin
      if Parts.Count < 2 then
      begin
        DoOutput(rsTermOllamaUnloadUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaUnload(Parts[1]);
    end
    else if Sub = 'copy' then
    begin
      if Parts.Count < 3 then
      begin
        DoOutput(rsTermOllamaCopyUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaCopy(Parts[1], Parts[2]);
    end
    else if Sub = 'create' then
    begin
      if Parts.Count < 3 then
      begin
        DoOutput(rsTermOllamaCreateUsage + LineEnding, True);
        Exit;
      end;
      HandleOllamaCreate(Parts[1], Parts[2]);
    end
    else if Sub = 'context' then
    begin
      if Parts.Count = 1 then
      begin
        Value := FAgent.OllamaManager.NumCtx;
        if Value = 0 then
          DoOutput(rsTermOllamaContextDefault + LineEnding, False)
        else
          DoOutput(Format('num_ctx: %d', [Value]) + LineEnding, False);
      end
      else if (Parts.Count <> 2) or not TryStrToInt(Parts[1], Value) or (Value < 0) then
        DoOutput(rsTermOllamaContextUsage + LineEnding, True)
      else
      begin
        FAgent.OllamaManager.NumCtx := Value;
        FAgent.ContextTotal := Value;

        if Value = 0 then
          DoOutput(rsTermOllamaContextReset + LineEnding, False)
        else
          DoOutput(Format(rsTermOllamaContextSet, [Value]) + LineEnding, False);
      end;
    end
    else if (Sub = 'version') or (Sub = '--version') or (Sub = '-v') then
      HandleOllamaVersion
    else if (Sub = 'help') or (Sub = '--help') or (Sub = '-h') then
      ProcessMarkdownChunk(FormatOllamaHelp + LineEnding, True)
    else
    begin
      DoOutput(rsError + Format(rsTermOllamaUnknownCommand, [Sub]) + LineEnding, True);
      DoOutput(rsTermOllamaHelpHint + LineEnding, True);
    end;
  finally
    Parts.Free;
  end;
end;

procedure TCustomTermManager.HandleOllamaList;
var
  Mgr: TCustomOllamaManager;
  PrevConnected: TConnectedEvent;
  PrevError: TOllamaErrorEvent;
  I: integer;
begin
  Mgr := FAgent.OllamaManager;
  DoOutput(Format(rsTermFetchingModelList, [Mgr.BaseURL]) + LineEnding, False);
  PrevConnected := Mgr.OnConnected;
  PrevError := Mgr.OnError;
  Mgr.OnConnected := @HandleOllamaConnected;
  Mgr.OnError := @HandleOllamaError;
  try
    FOllamaWaitModel := '';
    FOllamaOpDone := False;
    FOllamaOpKind := oekNone;
    FOllamaOpError := '';
    Mgr.RefreshModels;
    if not WaitOllamaOp(15000) then
    begin
      DoOutput(rsError + rsTermModelListTimeout + LineEnding, True);
      Exit;
    end;
  finally
    Mgr.OnConnected := PrevConnected;
    Mgr.OnError := PrevError;
  end;
  if FOllamaOpKind <> oekNone then
  begin
    DoOutput(rsError + FOllamaOpError + LineEnding, True);
    Exit;
  end;
  if Mgr.InstalledModels.Count = 0 then
  begin
    DoOutput(rsTermNoModelsInstalled + LineEnding, False);
    Exit;
  end;
  DoOutput(Format(rsTermInstalledModels, [Mgr.InstalledModels.Count]) + LineEnding, False);
  for I := 0 to Mgr.InstalledModels.Count - 1 do
    DoOutput('  ' + Mgr.InstalledModels[I] + LineEnding, False);
end;

function TCustomTermManager.BytesToHumanText(const ABytes: int64): string;
begin
  if ABytes >= int64(1024) * 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024.0 * 1024 * 1024)) + ' GB'
  else if ABytes >= 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024.0 * 1024)) + ' MB'
  else if ABytes >= 1024 then
    Result := FormatFloat('0.0', ABytes / 1024.0) + ' KB'
  else
    Result := IntToStr(ABytes) + ' B';
end;

procedure TCustomTermManager.RestoreTerminalHistory;
var
  Data: TJSONData;
  Messages: TJSONArray;
  Item: TJSONData;
  Entry: string;
  I: integer;
begin
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) or (FHistory.Count > 0) or (FAgent.ActiveChat.History = string.Empty) then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(FAgent.ActiveChat.History);
      if not (Data is TJSONArray) then
        Exit;

      Messages := TJSONArray(Data);
      for I := 0 to Messages.Count - 1 do
      begin
        if not (Messages.Items[I] is TJSONObject) then
          Continue;

        Item := Messages.Items[I];
        if TJSONObject(Item).Get('role', string.Empty) <> 'user' then
          Continue;

        Entry := TJSONObject(Item).Get('content', string.Empty);
        if Entry = string.Empty then
          Continue;

        // Restore the agent prefix so the input is classified correctly
        if FUsePrefixes then
          Entry := '?' + Entry;

        if (FHistory.Count = 0) or (FHistory[FHistory.Count - 1] <> Entry) then
          FHistory.Add(Entry);
      end;

      while FHistory.Count > FHistoryMax do
        FHistory.Delete(0);

      FAgent.ActiveChat.TerminalHistory.Assign(FHistory);
    except
      FHistory.Clear;
    end;
  finally
    Data.Free;
  end;
end;

procedure TCustomTermManager.RestoreActiveChat;
begin
  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    Exit;

  // Restore the working directory of the active chat
  if DirectoryExists(FAgent.ActiveChat.WorkingDirectory) then
    Path := FAgent.ActiveChat.WorkingDirectory
  else
    FAgent.ActiveChat.WorkingDirectory := GetEffectivePath;

  FHistory.Assign(FAgent.ActiveChat.TerminalHistory);
  RestoreTerminalHistory;
  FShellLog.Assign(FAgent.ActiveChat.ShellLog);

  // Use the default output color when clearing the screen
  SetColor(tcDefault);
  ClearScreen;

  // Replay the saved terminal output without recording it a second time
  FRestoringChat := True;
  try
    ReplayChatOutput(FAgent.ActiveChat.TerminalOutput);
  finally
    FRestoringChat := False;
  end;
end;

procedure TCustomTermManager.ClearChatBuffers(AClearTerminalHistory: boolean);
begin
  FShellLog.Clear;

  if AClearTerminalHistory then
    FHistory.Clear;

  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
  begin
    FAgent.ActiveChat.TerminalOutput := string.Empty;
    FAgent.ActiveChat.ShellLog.Clear;

    if AClearTerminalHistory then
      FAgent.ActiveChat.TerminalHistory.Clear;

    FAgent.ActiveChat.MarkSessionActive;
  end;
end;

procedure TCustomTermManager.SetCursorStyle(AStyle: TTermCursorStyle);
var
  Sequence: string;
  {$IFDEF WINDOWS}
  OutputHandle: THandle;
  ConsoleMode: DWORD;
  CursorInfo: TConsoleCursorInfo;
  {$ENDIF}
begin
  FCursorStyle := AStyle;

  {$IFDEF WINDOWS}
  CursorInfo := Default(TConsoleCursorInfo);
  OutputHandle := GetStdHandle(STD_OUTPUT_HANDLE);

  if AStyle = tcsThickUnderline then
  begin
    // Set a smaller cursor height for a thick underline
    if GetConsoleCursorInfo(OutputHandle, CursorInfo) then
    begin
      CursorInfo.dwSize := 25;
      CursorInfo.bVisible := True;
      SetConsoleCursorInfo(OutputHandle, CursorInfo);
    end;
    Exit;
  end;
  {$ENDIF}

  case AStyle of
    tcsDefault: Sequence := #27'[0 q';
    tcsBlinkingBlock: Sequence := #27'[1 q';
    tcsSteadyBlock: Sequence := #27'[2 q';
    tcsBlinkingUnderline: Sequence := #27'[3 q';
    tcsSteadyUnderline: Sequence := #27'[4 q';
    tcsBlinkingBar: Sequence := #27'[5 q';
    tcsSteadyBar: Sequence := #27'[6 q';
    tcsThickUnderline: Sequence := #27'[4 q';
    else
      ;
  end;

  {$IFDEF WINDOWS}
  // Enable virtual terminal processing for Windows Console
  ConsoleMode := 0;
  if not GetConsoleMode(OutputHandle, ConsoleMode) then
    Exit;

  if not SetConsoleMode(OutputHandle, ConsoleMode or $0004) then
    Exit;

  ConWriteUtf8(Sequence);
  {$ELSE}
  Write(Sequence);
  Flush(Output);
  {$ENDIF}
end;

function TCustomTermManager.RemoveLastInput: boolean;
var
  Chat: TAgentChat;
  Mark: TTerminalOutputMark;
  I: integer;
  {$IFDEF WINDOWS}
  Info: TConsoleScreenBufferInfo;
  Coord: TCoord;
  Count, Written: DWORD;
  DefaultAttr: word;
  {$ENDIF}
begin
  Result := False;
  FLastInputScreenCleared := False;

  if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
    Exit;

  Chat := FAgent.ActiveChat;

  // Get the last operation boundary
  if not Chat.GetLastOutputMark(Mark) then
    Exit;

  if (Mark.OutputStart < 0) or (Mark.OutputStart > Length(Chat.TerminalOutput)) then
    Exit;

  if (Mark.InputKind < Ord(Low(TTermInputKind))) or (Mark.InputKind > Ord(High(TTermInputKind))) then
    Exit;

  // Remove the last agent exchange, including tool messages
  if (Mark.InputKind = Ord(tikAgent)) and not FAgent.RemoveLastExchange then
    Exit;

  // Remove shell log entries created by this operation
  for I := 1 to Mark.ShellLogCount do
  begin
    if FShellLog.Count = 0 then
      Break;
    FShellLog.Delete(FShellLog.Count - 1);
  end;

  Chat.ShellLog.Assign(FShellLog);

  // Remove terminal output starting from the saved position
  Chat.TerminalOutput := Copy(Chat.TerminalOutput, 1, Mark.OutputStart);

  // Remove the completed operation mark
  Chat.DeleteLastOutputMark;

  // Mark the chat as modified after removing the last operation
  Chat.MarkSessionActive;

  {$IFDEF WINDOWS}
  // Clear the screen buffer from the saved input position
  Info := Default(TConsoleScreenBufferInfo);
  if (Mark.ScreenRow >= 0) and (Mark.ScreenCol >= 0) and GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) and
    (Mark.ScreenRow >= Info.srWindow.Top) and (Mark.ScreenRow <= Info.srWindow.Bottom) and
    (Mark.ScreenRow < Info.dwSize.Y) and (Mark.ScreenCol < Info.dwSize.X) then
  begin
    Coord.X := Mark.ScreenCol;
    Coord.Y := Mark.ScreenRow;
    Count := DWORD(Info.dwSize.X) * DWORD(Info.dwSize.Y - Mark.ScreenRow) - DWORD(Mark.ScreenCol);
    Written := 0;

    if (Count > 0) and FillConsoleOutputCharacter(GetStdHandle(STD_OUTPUT_HANDLE), ' ', Count, Coord, Written) and
      (Written = Count) then
    begin
      Written := 0;
      DefaultAttr := Info.wAttributes;

      // Get the default output attributes
      SetColor(tcDefault);
      if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
        DefaultAttr := Info.wAttributes;

      if FillConsoleOutputAttribute(GetStdHandle(STD_OUTPUT_HANDLE), DefaultAttr, Count, Coord, Written) and (Written = Count) then
      begin
        // Restore the previous prompt attributes
        SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE),
          DefaultAttr xor (DefaultAttr xor Info.wAttributes));
        FLastInputScreenCleared :=
          SetConsoleCursorPosition(GetStdHandle(STD_OUTPUT_HANDLE), Coord);
      end;
    end;
  end;
  {$ENDIF}

  Result := True;
end;

function TCustomTermManager.ConfirmDeleteChat(const AChatName: string): boolean;
  {$IFDEF WINDOWS}
var
  Handle: THandle;
  Rec: INPUT_RECORD;
  N: DWORD = 0;
  C: widechar;
  {$ELSE}
var
  Answer: string;
  {$ENDIF}
begin
  {$IFDEF WINDOWS}
  Result := False;
  Rec := Default(INPUT_RECORD);

  SetColor(tcErrorBadge);
  DoOutput(LineEnding + Format(rsTermDeleteChatConfirm, [AChatName]), False);
  SetColor(tcDefault);
  Flush(Output);

  Handle := GetStdHandle(STD_INPUT_HANDLE);
  if (Handle = 0) or (Handle = INVALID_HANDLE_VALUE) then
    Exit;

  while ReadConsoleInputW(Handle, Rec, 1, N) do
  begin
    if (Rec.EventType <> KEY_EVENT) or not Rec.Event.KeyEvent.bKeyDown then
      Continue;

    C := Rec.Event.KeyEvent.unicodechar;

    if Rec.Event.KeyEvent.wVirtualKeyCode = VK_RETURN then
      Break;

    if (C = 'y') or (C = 'Y') then
    begin
      Result := True;
      Write('y');
      Break;
    end;

    if (C = 'n') or (C = 'N') or (Rec.Event.KeyEvent.wVirtualKeyCode = VK_ESCAPE) then
    begin
      Write('n');
      Break;
    end;
  end;

  WriteLine(string.Empty);
  {$ELSE}
  Write(Format(rsTermDeleteChatConfirm, [AChatName]));
  ReadLn(Answer);
  Result := SameText(Trim(Answer), 'y') or SameText(Trim(Answer), 'yes');
  {$ENDIF}
end;

function TCustomTermManager.SaveConfiguration: boolean;
begin
  Result := SaveTermSettings(Self);
end;

function TCustomTermManager.LoadConfiguration: boolean;
begin
  BeginSettingsUpdate;
  try
    Result := LoadTermSettings(Self);
  finally
    EndSettingsUpdate;
    FSettingsLoaded := True;
  end;
end;

procedure TCustomTermManager.BeginSettingsUpdate;
begin
  Inc(FSettingsUpdateCount);
end;

procedure TCustomTermManager.EndSettingsUpdate;
begin
  if FSettingsUpdateCount > 0 then
    Dec(FSettingsUpdateCount);
end;

procedure TCustomTermManager.DoSettingsChanged;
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

procedure TCustomTermManager.HandleOllamaPs;
var
  Mgr: TCustomOllamaManager;
  PrevConnected: TConnectedEvent;
  PrevError: TOllamaErrorEvent;
  I: integer;
  ModelName, Json, ModelId, Digest, Runner, SizeStr, Processor, UntilText: string;
  Data: TJSONData;
  Obj: TJSONObject;
  Size, SizeVram, CtxLen: int64;
  CpuPct, GpuPct: integer;

// Decimal SI units with one decimal place, matches Ollama CLI HumanBytes2
  function HumanBytes2(const ABytes: int64): string;
  const
    UNITS: array[0..4] of string = ('B', 'KB', 'MB', 'GB', 'TB');
  var
    V: double;
    E: integer;
  begin
    if ABytes < 1000 then
      Exit(IntToStr(ABytes) + ' B');
    V := ABytes;
    E := 0;
    while (V >= 1000) and (E < 4) do
    begin
      V := V / 1000;
      Inc(E);
    end;
    Result := FormatFloat('0.0', V) + ' ' + UNITS[E];
  end;

  // Matches Ollama CLI HumanTime: Forever, Stopping..., N days/hours/minutes/seconds
  function HumanTime(const AExpiresAt: string): string;
  var
    Y, M, D, H, Mn, S: integer;
    ExpiresDate: TDateTime;
    DiffSec: int64;
    DiffDays: double;
  begin
    if AExpiresAt = '' then
      Exit(rsTermUnknown);
    // Ollama emits YYYY-MM-DDTHH:MM:SS.nnnnnnnnn+HH:MM, parse fixed prefix only
    if Length(AExpiresAt) < 19 then
      Exit(AExpiresAt);
    Y := StrToIntDef(Copy(AExpiresAt, 1, 4), -1);
    M := StrToIntDef(Copy(AExpiresAt, 6, 2), -1);
    D := StrToIntDef(Copy(AExpiresAt, 9, 2), -1);
    H := StrToIntDef(Copy(AExpiresAt, 12, 2), -1);
    Mn := StrToIntDef(Copy(AExpiresAt, 15, 2), -1);
    S := StrToIntDef(Copy(AExpiresAt, 18, 2), -1);
    if (Y < 2000) or (M < 1) or (M > 12) or (D < 1) or (D > 31) or (H < 0) or (H > 23) or (Mn < 0) or
      (Mn > 59) or (S < 0) or (S > 60) then
      Exit(AExpiresAt);
    try
      ExpiresDate := EncodeDateTime(Y, M, D, H, Mn, S, 0);
    except
      Exit(AExpiresAt);
    end;
    // keep_alive of -1 makes Ollama report a year far in the future
    if Y > 2100 then
      Exit(rsTermForever);
    // Ollama returns UTC, Now is local, compare in UTC to stay consistent
    DiffDays := ExpiresDate - LocalTimeToUniversal(Now);
    if DiffDays < 0 then
      Exit(rsTermStopping);
    DiffSec := Round(DiffDays * 24 * 60 * 60);
    if DiffSec >= 86400 then
      Result := Format(rsTermDays, [DiffSec div 86400])
    else if DiffSec >= 3600 then
      Result := Format(rsTermHours, [DiffSec div 3600])
    else if DiffSec >= 60 then
      Result := Format(rsTermMinutes, [DiffSec div 60])
    else
      Result := Format(rsTermSeconds, [DiffSec]);
  end;

begin
  Mgr := FAgent.OllamaManager;
  DoOutput(Format(rsTermFetchingRunningModels, [Mgr.BaseURL]) + LineEnding, False);
  PrevConnected := Mgr.OnConnected;
  PrevError := Mgr.OnError;
  Mgr.OnConnected := @HandleOllamaConnected;
  Mgr.OnError := @HandleOllamaError;
  try
    FOllamaWaitModel := '';
    FOllamaOpDone := False;
    FOllamaOpKind := oekNone;
    FOllamaOpError := '';
    Mgr.RefreshModels;
    if not WaitOllamaOp(15000) then
    begin
      DoOutput(rsError + rsTermRunningModelsTimeout + LineEnding, True);
      Exit;
    end;
  finally
    Mgr.OnConnected := PrevConnected;
    Mgr.OnError := PrevError;
  end;
  if FOllamaOpKind <> oekNone then
  begin
    DoOutput(rsError + FOllamaOpError + LineEnding, True);
    Exit;
  end;
  if Mgr.RunningModels.Count = 0 then
  begin
    DoOutput(rsTermNoRunningModels + LineEnding, False);
    Exit;
  end;
  // Columns match the ollama CLI: NAME ID SIZE PROCESSOR CONTEXT RUNNER UNTIL
  DoOutput(Format('%-20s %-15s %-10s %-20s %-10s %-12s %s', ['NAME', 'ID', 'SIZE', 'PROCESSOR', 'CONTEXT', 'RUNNER', 'UNTIL']) +
    LineEnding, False);
  for I := 0 to Mgr.RunningModels.Count - 1 do
  begin
    ModelName := Mgr.RunningModels[I];
    Json := Mgr.GetRunningModelJson(ModelName);
    ModelId := '-';
    SizeStr := rsTermUnknown;
    Processor := rsTermUnknown;
    Runner := '-';
    UntilText := rsTermUnknown;
    CtxLen := 0;
    if Json <> '' then
    begin
      Data := nil;
      try
        try
          Data := GetJSON(Json);
        except
          Data := nil;
        end;
        if (Data <> nil) and (Data.JSONType = jtObject) then
        begin
          Obj := TJSONObject(Data);
          // Digest is "sha256:hex", CLI shows first 12 chars after the colon
          Digest := Obj.Get('digest', '');
          if Pos(':', Digest) > 0 then
            Digest := Copy(Digest, Pos(':', Digest) + 1, MaxInt);
          if Length(Digest) >= 12 then
            ModelId := Copy(Digest, 1, 12)
          else if Digest <> '' then
            ModelId := Digest;
          Size := Obj.Get('size', int64(0));
          SizeVram := Obj.Get('size_vram', int64(0));
          CtxLen := Obj.Get('context_length', int64(0));
          // Runner is present in newer Ollama versions, '-' otherwise
          Runner := Obj.Get('runner', '-');
          if Runner = '' then
            Runner := '-';
          if Size > 0 then
          begin
            SizeStr := HumanBytes2(Size);
            // CLI shows CPU/GPU order, not GPU/CPU
            if SizeVram <= 0 then
              Processor := '100% CPU'
            else if SizeVram >= Size then
              Processor := '100% GPU'
            else
            begin
              CpuPct := Round((Size - SizeVram) * 100 / Size);
              GpuPct := 100 - CpuPct;
              Processor := Format('%d%%/%d%% CPU/GPU', [CpuPct, GpuPct]);
            end;
          end;
          UntilText := HumanTime(Obj.Get('expires_at', ''));
        end;
      finally
        Data.Free;
      end;
    end;
    DoOutput(Format('%-20s %-15s %-10s %-20s %-10d %-12s %s', [ModelName, ModelId, SizeStr, Processor, CtxLen, Runner, UntilText]) +
      LineEnding, False);
  end;
end;

procedure TCustomTermManager.HandleOllamaShow(const AModel: string);
var
  Json, ErrMsg: string;
  Kind: TOllamaErrorKind;
  Data: TJSONData;
begin
  DoOutput(Format(rsTermFetchingModelInfo, [AModel]) + LineEnding, False);
  Json := FAgent.OllamaManager.ShowModel(AModel, Kind, ErrMsg);
  if Kind <> oekNone then
  begin
    DoOutput(rsError + ErrMsg + LineEnding, True);
    Exit;
  end;
  Data := nil;
  try
    try
      Data := GetJSON(Json);
    except
      Data := nil;
    end;
    if Data <> nil then
      DoOutput(Data.FormatJSON + LineEnding, False)
    else
      DoOutput(Json + LineEnding, False);
  finally
    Data.Free;
  end;
end;

procedure TCustomTermManager.HandleOllamaTest(const AModel: string);
var
  Json, ErrMsg: string;
  Kind: TOllamaErrorKind;
  Data, Field: TJSONData;
  TotalDuration, LoadDuration: int64;
  PromptEvalDuration, EvalDuration: int64;
  PromptEvalCount, EvalCount: int64;
  TokensPerSecond: double;
begin
  DoOutput(Format(rsTermBenchmarkStart, [AModel]) + LineEnding, False);
  DoOutput(rsTermBenchmarkGenerating + LineEnding + LineEnding, False);

  Json := FAgent.OllamaManager.TestModel(AModel, Kind, ErrMsg);

  if Kind <> oekNone then
  begin
    DoOutput(rsError + ErrMsg + LineEnding, True);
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
    begin
      DoOutput(rsError + rsTermBenchmarkInvalidResponse + LineEnding, True);
      Exit;
    end;

    TotalDuration := 0;
    LoadDuration := 0;
    PromptEvalDuration := 0;
    EvalDuration := 0;
    PromptEvalCount := 0;
    EvalCount := 0;

    // Read generation statistics returned by Ollama
    Field := TJSONObject(Data).Find('total_duration');
    if Assigned(Field) then
      TotalDuration := Field.AsInt64;

    Field := TJSONObject(Data).Find('load_duration');
    if Assigned(Field) then
      LoadDuration := Field.AsInt64;

    Field := TJSONObject(Data).Find('prompt_eval_duration');
    if Assigned(Field) then
      PromptEvalDuration := Field.AsInt64;

    Field := TJSONObject(Data).Find('eval_duration');
    if Assigned(Field) then
      EvalDuration := Field.AsInt64;

    Field := TJSONObject(Data).Find('prompt_eval_count');
    if Assigned(Field) then
      PromptEvalCount := Field.AsInt64;

    Field := TJSONObject(Data).Find('eval_count');
    if Assigned(Field) then
      EvalCount := Field.AsInt64;

    DoOutput(rsTermBenchmarkResults + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkLoadDuration + ' %s s', [FormatFloat('0.00', LoadDuration / 1000000000.0)]) + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkPromptTokens + ' %d', [PromptEvalCount]) + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkPromptEvalTime + ' %s s', [FormatFloat('0.00', PromptEvalDuration / 1000000000.0)]) +
      LineEnding, False);
    if PromptEvalDuration > 0 then
      DoOutput(Format(rsTermBenchmarkPromptEvalRate + ' %s tokens/s',
        [FormatFloat('0.00', PromptEvalCount * 1000000000.0 / PromptEvalDuration)]) + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkGeneratedTokens + ' %d', [EvalCount]) + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkGenerationTime + ' %s s', [FormatFloat('0.00', EvalDuration / 1000000000.0)]) + LineEnding, False);
    TokensPerSecond := 0;
    if EvalDuration > 0 then
      TokensPerSecond := EvalCount * 1000000000.0 / EvalDuration;
    DoOutput(Format(rsTermBenchmarkGenerationRate + ' %s tokens/s', [FormatFloat('0.00', TokensPerSecond)]) + LineEnding, False);
    DoOutput(Format(rsTermBenchmarkTotalDuration + ' %s s', [FormatFloat('0.00', TotalDuration / 1000000000.0)]) + LineEnding, False);

  finally
    Data.Free;
  end;
end;

procedure TCustomTermManager.HandleOllamaPull(const AModel: string);
var
  Mgr: TCustomOllamaManager;
  PrevProgressDetail: TPullProgressDetailEvent;
  PrevRefreshed: TModelsRefreshedEvent;
  PrevError: TOllamaErrorEvent;
  LastActivityTick: QWord;
  LastPct: integer;
  LastStatus: string;
  CancelRequested: boolean;
begin
  Mgr := FAgent.OllamaManager;
  DoOutput(Format(rsTermPullingModel, [AModel, Mgr.BaseURL]) + LineEnding, False);
  PrevProgressDetail := Mgr.OnPullProgressDetail;
  PrevRefreshed := Mgr.OnModelsRefreshed;
  PrevError := Mgr.OnError;
  Mgr.OnPullProgressDetail := @HandleOllamaPullProgress;
  Mgr.OnModelsRefreshed := @HandleOllamaModelsRefreshed;
  Mgr.OnError := @HandleOllamaError;
  try
    FOllamaWaitModel := AModel;
    FOllamaOpDone := False;
    FOllamaOpKind := oekNone;
    FOllamaOpError := '';
    FOllamaPullPct := -1;
    FOllamaPullLastStep := -1;
    FOllamaPullStatus := string.Empty;
    FOllamaPullLineLength := 0;
    LastPct := -1;
    LastStatus := string.Empty;
    Mgr.PullModel(AModel);
    LastActivityTick := GetTickCount64;
    CancelRequested := False;
    while not FOllamaOpDone do
    begin
      CheckSynchronize(50);

      // Cancel the pull when Escape is confirmed
      if not CancelRequested and CheckAndConsumeCancel then
      begin
        CancelRequested := True;
        Mgr.CancelPullModel(AModel);
      end;

      // Reset inactivity clock whenever progress or status advances
      if (FOllamaPullPct <> LastPct) or (FOllamaPullStatus <> LastStatus) then
      begin
        LastPct := FOllamaPullPct;
        LastStatus := FOllamaPullStatus;
        LastActivityTick := GetTickCount64;
      end;
      if GetTickCount64 - LastActivityTick >= QWord(60000) then
      begin
        DoOutput(rsError + rsTermPullNoProgress + LineEnding, True);
        Exit;
      end;
    end;
  finally
    Mgr.OnPullProgressDetail := PrevProgressDetail;
    Mgr.OnModelsRefreshed := PrevRefreshed;
    Mgr.OnError := PrevError;
  end;

  // Finish the progress line before displaying the operation result
  if FOllamaPullLineLength > 0 then
  begin
    DoOutput(LineEnding, False);
    FOllamaPullLineLength := 0;
  end;

  if FOllamaOpKind = oekCancelled then
  begin
    DoOutput(Format(rsTermPullCancelled, [AModel]) + LineEnding, False);
    Exit;
  end;
  if FOllamaOpKind <> oekNone then
  begin
    DoOutput(rsError + FOllamaOpError + LineEnding, True);
    Exit;
  end;
  DoOutput(Format(rsTermPullComplete, [AModel]) + LineEnding, False);
end;

procedure TCustomTermManager.HandleOllamaRm(const AModel: string);
var
  Mgr: TCustomOllamaManager;
  PrevError: TOllamaErrorEvent;
begin
  Mgr := FAgent.OllamaManager;
  DoOutput(Format(rsTermDeletingModel, [AModel]) + LineEnding, False);
  PrevError := Mgr.OnError;
  Mgr.OnError := @HandleOllamaError;
  try
    FOllamaWaitModel := '';
    FOllamaOpDone := False;
    FOllamaOpKind := oekNone;
    FOllamaOpError := '';
    Mgr.DeleteModel(AModel);
  finally
    Mgr.OnError := PrevError;
  end;
  if FOllamaOpKind <> oekNone then
  begin
    DoOutput(rsError + FOllamaOpError + LineEnding, True);
    Exit;
  end;
  DoOutput(Format(rsTermModelDeleted, [AModel]) + LineEnding, False);
end;

procedure TCustomTermManager.HandleOllamaStop(const AModel: string);
var
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  DoOutput(Format(rsTermUnloadingModel, [AModel]) + LineEnding, False);
  if FAgent.OllamaManager.UnloadModelSync(AModel, Kind, ErrMsg) then
    DoOutput(Format(rsTermModelUnloaded, [AModel]) + LineEnding, False)
  else
    DoOutput(rsError + ErrMsg + LineEnding, True);
end;

procedure TCustomTermManager.HandleOllamaLoad(const AModel: string);
var
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  DoOutput(Format(rsTermLoadingModel, [AModel]) + LineEnding, False);
  if FAgent.OllamaManager.LoadModelSync(AModel, Kind, ErrMsg) then
    DoOutput(Format(rsTermModelLoaded, [AModel]) + LineEnding, False)
  else
    DoOutput(rsError + ErrMsg + LineEnding, True);
end;

procedure TCustomTermManager.HandleOllamaUnload(const AModel: string);
begin
  HandleOllamaStop(AModel);
end;

procedure TCustomTermManager.HandleOllamaCopy(const ASource, ADest: string);
var
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  DoOutput(Format(rsTermCopyingModel, [ASource, ADest]) + LineEnding, False);
  if FAgent.OllamaManager.CopyModel(ASource, ADest, Kind, ErrMsg) then
    DoOutput(Format(rsTermModelCopied, [ASource, ADest]) + LineEnding, False)
  else
    DoOutput(rsError + ErrMsg + LineEnding, True);
end;

procedure TCustomTermManager.HandleOllamaCreate(const AName, AFile: string);
var
  Kind: TOllamaErrorKind;
  ErrMsg, Content: string;
begin
  if not FileExists(AFile) then
  begin
    DoOutput(Format(rsError + rsTermFileNotFound, [AFile]) + LineEnding, True);
    Exit;
  end;
  DoOutput(Format(rsTermCreatingModel, [AName, AFile]) + LineEnding, False);
  Content := ReadSmallTextFile(AFile);
  if Content = '' then
  begin
    DoOutput(rsError + Format(rsTermCannotReadFile, [AFile]) + LineEnding, True);
    Exit;
  end;
  if FAgent.OllamaManager.CreateModel(AName, Content, Kind, ErrMsg) then
    DoOutput(Format(rsTermModelCreated, [AName]) + LineEnding, False)
  else
    DoOutput(rsError + ErrMsg + LineEnding, True);
end;

procedure TCustomTermManager.HandleOllamaVersion;
var
  Kind: TOllamaErrorKind;
  ErrMsg, Ver: string;
begin
  Ver := FAgent.OllamaManager.GetVersion(Kind, ErrMsg);
  if Kind <> oekNone then
    DoOutput(rsError + ErrMsg + LineEnding, True)
  else
    DoOutput(Format(rsTermOllamaVersion, [Ver]) + LineEnding, False);
end;

procedure TCustomTermManager.HandleModelsCommand(const AArg: string);
var
  ListText, ErrMsg: string;
begin
  if not Assigned(FAgent) then
  begin
    DoOutput(rsError + rsTermNoAgentAttached + LineEnding, True);
    Exit;
  end;
  if not Assigned(FAgent.OllamaManager) then
  begin
    DoOutput(rsError + rsTermAgentManagerMissing + LineEnding, True);
    Exit;
  end;
  // "models" always refreshes from the server
  if LowerCase(Trim(AArg)) <> '' then
    DoOutput(Format(rsTermModelsRefreshHint, [FAgent.OllamaManager.BaseURL]) + LineEnding, True);
  DoOutput(Format(rsTermQueryingServer, [FAgent.OllamaManager.BaseURL]) + LineEnding, False);
  ListText := FormatModelsList(FAgent, ErrMsg);
  if ErrMsg <> '' then
    DoOutput(rsError + ErrMsg + LineEnding, True)
  else
    DoOutput(ListText, False);
end;

procedure TCustomTermManager.PumpOutput(const AData: rawbytestring; AIsStderr: boolean; AFinal: boolean);
var
  Tmp, Pending: rawbytestring;
  I, J, TailLength, ProcessLength: SizeInt;
  B: byte;
begin
  if AIsStderr then
    Pending := FStdErrPending
  else
    Pending := FStdOutPending;

  Pending := Pending + AData;

  if Length(Pending) = 0 then
    Exit;

  TailLength := 0;

  if not AFinal then
  begin
    I := Length(Pending);

    while (I > 0) and ((Ord(Pending[I]) and $C0) = $80) and (TailLength < 3) do
    begin
      Inc(TailLength);
      Dec(I);
    end;

    if I > 0 then
    begin
      B := Ord(Pending[I]);

      if (B >= $C2) and (B <= $DF) then
        J := 2
      else if (B >= $E0) and (B <= $EF) then
        J := 3
      else if (B >= $F0) and (B <= $F4) then
        J := 4
      else
        J := 0;

      if (J > 0) and (Length(Pending) - I + 1 < J) then
        TailLength := Length(Pending) - I + 1
      else
        TailLength := 0;
    end
    else
      TailLength := 0;
  end;

  ProcessLength := Length(Pending) - TailLength;

  if ProcessLength <= 0 then
  begin
    if AIsStderr then
      FStdErrPending := Pending
    else
      FStdOutPending := Pending;
    Exit;
  end;

  Tmp := Copy(Pending, 1, ProcessLength);
  Delete(Pending, 1, ProcessLength);

  if AIsStderr then
    FStdErrPending := Pending
  else
    FStdOutPending := Pending;

  if not Tmp.IsValidUTF8 then
  begin
    {$IFDEF WINDOWS}
    SetCodePage(Tmp, GetOEMCP, False);
  {$ELSE}
    SetCodePage(Tmp, DefaultSystemCodePage, False);
  {$ENDIF}
    SetCodePage(Tmp, CP_UTF8, True);
  end;

  DoOutput(string(Tmp), AIsStderr);
end;

function TCustomTermManager.ExecuteCommand(const ACommand: string): integer;
var
  Process: TProcess;
  Buffer: TProcessBuffer;
  BytesRead: longint;
  RawData: rawbytestring;
  StartTime: TDateTime;
  N: integer;
  DrivePath: string;
  CommandText: string;
  CommandName: string;
  P: integer;
  IsInteractive: boolean;
  HasMultipleLines: boolean;
  ShellFamily: TShellFamily;
  {$IFDEF WINDOWS}
  InHandle: THandle;
  InMode: DWORD = 0;
  InModeSaved: boolean;
  ScriptFileName: string;
  CwdFileName: string;
  CwdPath: string;
  TempFileName: string;
  {$ENDIF}
begin
  Result := -1;
  Buffer := Default(TProcessBuffer);
  if ACommand = '' then
    Exit;
  FStdOutPending := '';
  FStdErrPending := '';
  ShellFamily := DetectShellFamily(FShellExec);

  // Drive switch "d:", "d:\", "d:\path" must run in-process
  if (ShellFamily in [sfCmd, sfPowerShell]) and (Length(ACommand) >= 2) and (ACommand[2] = ':') and
    (ACommand[1] in ['a'..'z', 'A'..'Z']) and ((Length(ACommand) = 2) or ((Length(ACommand) >= 3) and (ACommand[3] = PathDelim))) and
    (Pos(' ', ACommand) = 0) and (Pos(#9, ACommand) = 0) and not FileExists(ACommand) then
  begin
    if Length(ACommand) = 2 then
      DrivePath := UpCase(ACommand[1]) + ':\'
    else
      DrivePath := IncludeTrailingPathDelimiter(UpCase(ACommand[1]) + ':') + Copy(ACommand, 4, MaxInt);
    DrivePath := ExpandFileName(DrivePath);
    if DirectoryExists(DrivePath) then
    begin
      SetPath(DrivePath);
      Result := 0;
    end
    else
    begin
      DoOutput(Format(rsTermDirectoryNotFound, [ACommand]) + LineEnding, True);
      Result := 1;
    end;
    Exit;
  end;

  // Detect commands that require direct console access
  CommandText := TrimLeft(ACommand);
  HasMultipleLines := (Pos(#10, CommandText) > 0) or (Pos(#13, CommandText) > 0);

  // Use only the first line when identifying the command
  P := Pos(#10, CommandText);
  if P > 0 then
    SetLength(CommandText, P - 1);
  CommandText := TrimRight(CommandText);

  if (CommandText <> '') and (CommandText[1] = '"') then
  begin
    P := Pos('"', Copy(CommandText, 2, MaxInt));
    if P > 0 then
      CommandName := Copy(CommandText, 2, P - 1)
    else
      CommandName := CommandText;
  end
  else
  begin
    P := Pos(' ', CommandText);
    if P = 0 then
      P := Pos(#9, CommandText);
    if P > 0 then
      CommandName := Copy(CommandText, 1, P - 1)
    else
      CommandName := CommandText;
  end;

  CommandName := LowerCase(ExtractFileName(StringReplace(CommandName, '\', '/', [rfReplaceAll])));

  // Multi-line scripts with interactive commands require direct console access
  IsInteractive := FStartupScript or (not HasMultipleLines and ((Pos('|' + CommandName + '|', INTERACTIVE_COMMANDS) > 0) or
    ((CommandName = 'set') and (Pos('/p', LowerCase(CommandText)) > 0)))) or ((ShellFamily = sfCmd) and
    HasMultipleLines and HasPauseCommand(ACommand)) or ((ShellFamily = sfPowerShell) and HasMultipleLines and
    (Pos('git filter-repo', LowerCase(ACommand)) > 0));

  RawData := '';
  {$IFDEF WINDOWS}
  ScriptFileName := string.Empty;
  CwdFileName := string.Empty;
  TempFileName := string.Empty;
  {$ENDIF}
  Process := TProcess.Create(nil);
  {$IFDEF WINDOWS}
  InModeSaved := False;
  {$ENDIF}
  try
    Process.Executable := FShellExec;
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
        else
          Process.Parameters.Add(ACommand);
      end;

      sfPowerShell:
      begin
        if HasMultipleLines then
        begin
          CreatePowerShellScript(ACommand, TempFileName, ScriptFileName, CwdFileName);

          Process.Parameters.Add('-NoProfile');
          Process.Parameters.Add('-OutputFormat');
          Process.Parameters.Add('Text');
          Process.Parameters.Add('-ExecutionPolicy');
          Process.Parameters.Add('Bypass');
          Process.Parameters.Add('-File');
          Process.Parameters.Add(ScriptFileName);
        end
        else
        begin
          Process.Parameters.Add('-NoProfile');
          Process.Parameters.Add('-OutputFormat');
          Process.Parameters.Add('Text');
          Process.Parameters.Add('-ExecutionPolicy');
          Process.Parameters.Add('Bypass');
          Process.Parameters.Add('-EncodedCommand');
          Process.Parameters.Add(EncodePowerShellCommand('$ProgressPreference = ''SilentlyContinue''; ' +
            '$utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false; ' +
            '[Console]::OutputEncoding = $utf8; $OutputEncoding = $utf8; ' + ACommand));
        end;
      end;

      sfUnix:
      begin
        Process.Parameters.Add('-c');
        Process.Parameters.Add(ACommand);
      end;

      else
        // Unknown shells receive the command without shell-specific wrappers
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

    if IsInteractive then
    begin
      Process.Options := [];
      {$IFDEF WINDOWS}
      // Restore standard console input mode for the interactive process
      InHandle := GetStdHandle(STD_INPUT_HANDLE);
      InModeSaved := GetConsoleMode(InHandle, InMode);
      if InModeSaved then
        SetConsoleMode(InHandle, InMode or ENABLE_ECHO_INPUT or ENABLE_LINE_INPUT or ENABLE_PROCESSED_INPUT);
  {$ENDIF}
    end
    else
      Process.Options := [poUsePipes, poNoConsole];

    Process.CurrentDirectory := GetEffectivePath;
    {$IFDEF WINDOWS}
    if not IsInteractive then
    begin
      FEscPending := False;
      ClearCancelKeyState;
    end;
  {$ENDIF}
    Process.Execute;
    StartTime := Now;

    if IsInteractive then
    begin
      // Wait for the interactive process without capturing its console output
      while Process.Running do
      begin
        if (FCommandTimeout > 0) and (MilliSecondsBetween(Now, StartTime) >= FCommandTimeout) then
        begin
          Process.Terminate(1);
          DoOutput(LineEnding + rsTermTimeout + LineEnding, True);
          Break;
        end;
        Sleep(10);
      end;

      Result := Process.ExitStatus;
      Exit;
    end;

    while Process.Running do
    begin
      if (FCommandTimeout > 0) and (MilliSecondsBetween(Now, StartTime) >= FCommandTimeout) then
      begin
        Process.Terminate(1);
        DoOutput(LineEnding + rsTermTimeout + LineEnding, True);
        Break;
      end;
      {$IFDEF WINDOWS}
      if CheckAndConsumeCancel then
      begin
        Process.Terminate(1);
        DoOutput(LineEnding + rsTermInterrupted + LineEnding, True);
        Break;
      end;
  {$ENDIF}

      if Process.Output.NumBytesAvailable > 0 then
      begin
        N := Process.Output.NumBytesAvailable;
        if N > SizeOf(Buffer) then
          N := SizeOf(Buffer);
        BytesRead := Process.Output.Read(Buffer[0], N);
        if BytesRead > 0 then
        begin
          SetLength(RawData, BytesRead);
          Move(Buffer[0], RawData[1], BytesRead);
          PumpOutput(RawData, False);
        end;
      end;

      if Process.Stderr.NumBytesAvailable > 0 then
      begin
        N := Process.Stderr.NumBytesAvailable;
        if N > SizeOf(Buffer) then
          N := SizeOf(Buffer);
        BytesRead := Process.Stderr.Read(Buffer[0], N);
        if BytesRead > 0 then
        begin
          SetLength(RawData, BytesRead);
          Move(Buffer[0], RawData[1], BytesRead);
          PumpOutput(RawData, True);
        end;
      end;

      Sleep(10);
    end;

    // Drain remaining output after termination
    while Process.Output.NumBytesAvailable > 0 do
    begin
      N := Process.Output.NumBytesAvailable;
      if N > SizeOf(Buffer) then
        N := SizeOf(Buffer);
      BytesRead := Process.Output.Read(Buffer[0], N);
      if BytesRead > 0 then
      begin
        SetLength(RawData, BytesRead);
        Move(Buffer[0], RawData[1], BytesRead);
        PumpOutput(RawData, False);
      end;
    end;
    while Process.Stderr.NumBytesAvailable > 0 do
    begin
      N := Process.Stderr.NumBytesAvailable;
      if N > SizeOf(Buffer) then
        N := SizeOf(Buffer);
      BytesRead := Process.Stderr.Read(Buffer[0], N);
      if BytesRead > 0 then
      begin
        SetLength(RawData, BytesRead);
        Move(Buffer[0], RawData[1], BytesRead);
        PumpOutput(RawData, True);
      end;
    end;

    PumpOutput('', False, True);
    PumpOutput('', True, True);

    // Restore the working directory after a multi-line batch script
    {$IFDEF WINDOWS}
    if HasMultipleLines and (CwdFileName <> '') and FileExists(CwdFileName) then
    begin
      CwdPath := Trim(ReadSmallTextFile(CwdFileName));
      if DirectoryExists(CwdPath) then
        SetPath(CwdPath);
    end;
  {$ENDIF}

    Result := Process.ExitStatus;
  finally
    {$IFDEF WINDOWS}
    if IsInteractive and InModeSaved then
      SetConsoleMode(InHandle, InMode);
  {$ENDIF}
    Process.Free;
    {$IFDEF WINDOWS}
    // Remove temporary files after execution
    if (ScriptFileName <> '') and FileExists(ScriptFileName) then
      SysUtils.DeleteFile(ScriptFileName);
    if (TempFileName <> '') and FileExists(TempFileName) then
      SysUtils.DeleteFile(TempFileName);
    if (CwdFileName <> '') and FileExists(CwdFileName) then
      SysUtils.DeleteFile(CwdFileName);
  {$ENDIF}
  end;
end;

procedure TCustomTermManager.ResetEscPending;
begin
  FEscPending := False;
end;

function TCustomTermManager.SetStartupScript(const AFileName: string; out AErrorMsg: string): boolean;
var
  Extension, ScriptPath, SelectedShell, Command: string;
begin
  Result := False;
  AErrorMsg := string.Empty;
  FStartupCommand := string.Empty;
  FStartupScript := False;

  if not FileExists(AFileName) then
  begin
    AErrorMsg := Format(rsTermScriptFileNotFound, [AFileName]);
    Exit;
  end;

  ScriptPath := ExpandFileName(AFileName);
  Extension := LowerCase(ExtractFileExt(ScriptPath));

  case Extension of
    '.ps1':
    begin
      // Reuse the configured PowerShell executable when possible
      if DetectShellFamily(FShellExec) = sfPowerShell then
        SelectedShell := FShellExec
      else
      begin
        {$IFDEF WINDOWS}
        SelectedShell := 'powershell.exe';
  {$ELSE}
        SelectedShell := 'pwsh';
  {$ENDIF}
      end;

      Command := '& ' + '''' + StringReplace(ScriptPath, '''', '''''', [rfReplaceAll]) + '''';
    end;

    '.bat', '.cmd':
    begin
      {$IFDEF WINDOWS}
      SelectedShell := 'cmd.exe';
      Command := '""' + ScriptPath + '""';
  {$ELSE}
      AErrorMsg := Format(rsTermBatchScriptsUnsupported, [Extension]);
      Exit;
  {$ENDIF}
    end;

    else
    begin
      AErrorMsg := Format(rsTermScriptExtensionUnsupported, [Extension]);
      Exit;
    end;
  end;

  FShellExec := SelectedShell;
  FStartupCommand := Command;
  FStartupScript := True;
  Result := True;
end;

procedure TCustomTermManager.AddToHistory(const ALine: string);
var
  Tagged: rawbytestring;
begin
  if ALine = '' then
    Exit;
  // Skip meta and chat control commands such as exit, quit, cls
  if IsChatControlCommand(ALine) then
    Exit;
  // Tag as UTF-8 without recoding so SetCodePage works on RawByteString
  Tagged := ALine;
  SetCodePage(Tagged, CP_UTF8, False);
  if (FHistory.Count > 0) and (FHistory[FHistory.Count - 1] = Tagged) then
    Exit;
  FHistory.Add(Tagged);
  while FHistory.Count > FHistoryMax do
    FHistory.Delete(0);

  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
  begin
    FAgent.ActiveChat.TerminalHistory.Assign(FHistory);
    FAgent.ActiveChat.MarkSessionActive;
  end;
end;

procedure TCustomTermManager.Run;
var
  Line, Payload: string;
  Kind: TTermInputKind;
  UseStartupPrompt, UseStartupCommand: boolean;
  Allow: boolean;
  CancelledShown: boolean;
  WaitShown: boolean;
  StartTick: QWord;
  Mark: TTerminalOutputMark;
  SelectedShell, OldShell: string;
  {$IFDEF WINDOWS}
  InHandle: THandle;
  InMode: DWORD = 0;
  InModeSaved: boolean;
  {$ENDIF}
begin
  // Restore the previous chat only in interactive mode
  if not FBatchMode and not FStartupScript then
    RestoreActiveChat;

  {$IFDEF WINDOWS}
  // Force UTF-8 everywhere so OEM->UTF-8 conversion is consistent
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  SetConsoleCP(CP_UTF8);
  SetConsoleOutputCP(CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(ErrOutput, CP_UTF8);
  // Disable console echo and line editing, we draw input ourselves
  InHandle := GetStdHandle(STD_INPUT_HANDLE);
  InModeSaved := GetConsoleMode(InHandle, InMode);
  if InModeSaved then
    SetConsoleMode(InHandle, InMode and not (ENABLE_ECHO_INPUT or ENABLE_LINE_INPUT or ENABLE_PROCESSED_INPUT));
  {$ENDIF}

  if not FBatchMode then
  begin
    // Show and clear the one-time startup message before the welcome banner
    if FStartupMessage <> string.Empty then
    begin
      FSuppressChatOutput := True;
      try
        ProcessMarkdownChunk(FStartupMessage, True);
        WriteLine(string.Empty);
        WriteLine(string.Empty);
      finally
        FSuppressChatOutput := False;
        FStartupMessage := string.Empty;
      end;
    end;

    ShowWelcomeBanner;
  end;

  // Start with explicit default color so prompt and banner match scheme
  SetColor(tcDefault);
  UseStartupPrompt := FStartupPrompt <> string.Empty;
  UseStartupCommand := FStartupCommand <> string.Empty;

  FAgentResult := string.Empty;
  FAgentError := string.Empty;
  FRunning := True;
  FLastExitCode := 0;
  try
    while FRunning do
    begin
      UpdateConsoleTitle;

      if UseStartupCommand then
        Line := FStartupCommand
      else if UseStartupPrompt then
      begin
        // Refresh context information before displaying the startup prompt
        if Assigned(FAgent) then
          FAgent.RefreshContextInfo(False);

        Line := '?' + FStartupPrompt;
        FStartupPrompt := string.Empty;
        UseStartupPrompt := False;

        // Display and record the initial agent request
        WriteLine(GetPromptText + Line, False);
        AddToHistory(Line);

        if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
          FPendingOutputStart := Length(FAgent.ActiveChat.TerminalOutput);

        AppendChatOutput(GetPromptText + Line + LineEnding);
      end
      else
        Line := ReadLine;

      if not FRunning then
        Break;

      if UseStartupCommand then
      begin
        UseStartupCommand := False;
        FStartupCommand := string.Empty;
        Kind := tikCommand;
        Payload := Line;
      end
      else
      begin
        // Switch the active shell when a prefix is entered alone
        if FUsePrefixes and (Length(Trim(Line)) = 1) and ((Trim(Line)[1] in ['@', '%']) or
          ((Line <> string.Empty) and (Line[1] = '#') and FPowerShellPrefixEntered)) then
        begin
          SelectedShell := GetShellByPrefix(Trim(Line)[1]);
          if SelectedShell = string.Empty then
            WriteLine(Format(rsTermUnsupportedShellPrefix, [Trim(Line)]), True)
          else
          begin
            // Store the shell switch as a removable terminal operation
            if Assigned(FAgent) and Assigned(FAgent.ActiveChat) and (FPendingOutputStart >= 0) then
            begin
              Mark := Default(TTerminalOutputMark);
              Mark.OutputStart := FPendingOutputStart;
              Mark.InputKind := Ord(tikCommand);
              Mark.ShellLogCount := 0;
              Mark.ScreenRow := FPendingScreenRow;
              Mark.ScreenCol := FPendingScreenCol;
              FAgent.ActiveChat.AddOutputMark(Mark);
            end;

            ShellExec := SelectedShell;
            AddToHistory(Trim(Line));
            WriteLine('Shell: ' + ExtractFileName(FShellExec), False);
          end;

          FPendingOutputStart := -1;
          FPendingScreenRow := -1;
          FPendingScreenCol := -1;
          FPowerShellPrefixEntered := False;
          Continue;
        end;

        Kind := ClassifyLine(Line, Payload);
        if Kind = tikEmpty then
          Continue;
      end;
      Allow := True;
      DoRoute(Line, Payload, Kind, Allow);
      if not Allow then
      begin
        if FBatchMode or FStartupScript then
        begin
          FRunning := False;
          FStartupScript := False;
        end;
        Continue;
      end;

      FCurrentOutputMark := False;

      // Store the accepted input in the active chat output stack
      if Assigned(FAgent) and Assigned(FAgent.ActiveChat) and (FPendingOutputStart >= 0) and (Kind <> tikEmpty) then
      begin
        Mark := Default(TTerminalOutputMark);
        Mark.OutputStart := FPendingOutputStart;

        // Treat blocked agent requests as terminal commands for history removal
        if (Kind = tikAgent) and Assigned(FAgent.OllamaManager) and not FAgent.OllamaManager.Active then
          Mark.InputKind := Ord(tikCommand)
        else
          Mark.InputKind := Ord(Kind);

        Mark.ShellLogCount := 0;
        Mark.ScreenRow := FPendingScreenRow;
        Mark.ScreenCol := FPendingScreenCol;
        FAgent.ActiveChat.AddOutputMark(Mark);
        FCurrentOutputMark := True;
      end;

      FPendingOutputStart := -1;
      FPendingScreenRow := -1;
      FPendingScreenCol := -1;

      if FCommandShellError <> string.Empty then
      begin
        WriteLine(FCommandShellError, True);
        if FBatchMode or FStartupScript then
        begin
          FAgentError := FCommandShellError;
          FLastExitCode := 1;
          FRunning := False;
          FStartupScript := False;
        end;
        Continue;
      end;

      case Kind of
        tikBuiltin:
        begin
          FCaptureCommand := Payload;
          FCaptureOutput := '';
          FCaptureError := False;
          FCapturing := True;
          try
            HandleBuiltin(Payload);
          finally
            FCapturing := False;
            // Meta commands like cls and exit are not relevant to the model
            if not IsMetaCommand(FCaptureCommand) then
              RecordShellOperation(FCaptureCommand, FCaptureOutput, FCaptureError);
          end;
        end;
        tikCommand:
        begin
          FCaptureCommand := Payload;
          FCaptureOutput := '';
          FCaptureError := False;
          FCapturing := True;
          OldShell := FShellExec;
          if FCommandShell <> string.Empty then
            FShellExec := FCommandShell;

          try
            FLastExitCode := ExecuteCommand(Payload);
          finally
            FShellExec := OldShell;
            FCapturing := False;
            RecordShellOperation(FCaptureCommand, FCaptureOutput, FCaptureError);

            // Leave one empty line between command output and the next prompt
            if not FLastCharWasNewLine then
              WriteLine('', False);
            WriteLine('', False);
          end;
        end;
        tikAgent:
          if Assigned(FAgent) then
          begin
            // Reject requests when the model manager is disabled
            if Assigned(FAgent.OllamaManager) and not FAgent.OllamaManager.Active then
            begin
              WriteLine(rsTermModelDisabled, True);
              if FBatchMode or FStartupScript then
              begin
                FAgentError := rsTermModelDisabled;
                FLastExitCode := 1;
                FRunning := False;
                FStartupScript := False;
              end;
              Continue;
            end;

            // Pass shell history to the agent as prelude context
            if FShellHistory.Enabled and (FShellLog.Count > 0) then
            begin
              if FAgent.ContextPrelude <> '' then
                FAgent.ContextPrelude := FAgent.ContextPrelude + #10#10 + BuildShellContext
              else
                FAgent.ContextPrelude := BuildShellContext;
              if FShellHistory.ClearOnAgentRun then
              begin
                FShellLog.Clear;
                if Assigned(FAgent.ActiveChat) then
                begin
                  FAgent.ActiveChat.ShellLog.Clear;
                  FAgent.ActiveChat.MarkSessionActive;
                end;
              end;
            end;
            // Save user handlers and tool logging settings
            FPrevAgentOnChunk := FAgent.OnChunk;
            FPrevAgentOnThinking := FAgent.OnThinking;
            FPrevAgentOnToolCall := FAgent.OnToolCall;
            FPrevAgentOnToolPreview := FAgent.OnToolPreview;
            FPrevAgentOnToolResult := FAgent.OnToolResult;
            FPrevAgentOnPlan := FAgent.OnPlan;
            FPrevAgentOnFinish := FAgent.OnFinish;
            FPrevAgentOnChatChanged := FAgent.OnChatChanged;
            FPrevAgentOnAskUser := FAgent.OnAskUser;
            FPrevAgentOnSuggestInput := FAgent.OnSuggestInput;
            FPrevAgentOnContextUsage := FAgent.OnContextUsage;

            // Suppress the agent's raw tool result preview
            FAgentLogToolResult := FAgent.LogToolResult;
            FAgent.LogToolResult := False;
            FAgent.OnChunk := @HandleAgentChunk;
            FAgent.OnThinking := @HandleAgentThinking;
            FAgent.OnToolCall := @HandleAgentToolCall;
            FAgent.OnToolPreview := @HandleAgentToolPreview;
            FAgent.OnToolResult := @HandleAgentToolResult;
            FAgent.OnPlan := @HandleAgentPlan;
            FAgent.OnFinish := @HandleAgentFinish;
            FAgent.OnChatChanged := @HandleAgentChatChanged;
            FAgent.OnAskUser := @HandleAgentAskUser;
            FAgent.OnSuggestInput := @HandleAgentSuggestInput;
            FAgent.OnContextUsage := @HandleAgentContextUsage;
            try
              FFirstChunkSeen := False;
              FAnswerBlockStarted := False;
              FPendingSuggestedInput := string.Empty;
              FHasPendingSuggestedInput := False;
              FEscPending := False;
              {$IFDEF WINDOWS}
              ClearCancelKeyState;
  {$ENDIF}
              FAgent.RunAsync(Payload);
              // Pump events and watch for Esc so user can cancel
              StartTick := GetTickCount64;
              WaitShown := False;
              CancelledShown := False;
              while not FAgent.Done do
              begin
                CheckSynchronize(50);
                // After WaitCheckDelayMs of silence show one hint, distinguishing
                // reachable server from unreachable with a plain TCP check
                if (not WaitShown) and (not FFirstChunkSeen) and (FWaitCheckDelayMs > 0) and
                  (GetTickCount64 - StartTick >= QWord(FWaitCheckDelayMs)) then
                begin
                  if Assigned(FAgent.OllamaManager) and not FAgent.OllamaManager.CheckServerReachableQuick(500) then
                    WriteLine(string(FWaitServerDownHint), True)
                  else
                    WriteLine(string(FWaitSlowHint), True);
                  WaitShown := True;
                end;
                if not CancelledShown and CheckAndConsumeCancel then
                begin
                  {$IFDEF WINDOWS}
                  if not FShowThinking then
                    ClearThinkingWindow;
  {$ENDIF}
                  FAgent.Cancel;
                  WriteLine(rsTermCancelling, True);
                  CancelledShown := True;
                end;
              end;
              CheckSynchronize(0);
              // Ensure prompt starts on a fresh line even if finish was missed
              if not FLastCharWasNewLine then
                WriteLine('', False);
            finally
              // Restore user handlers so designer state is preserved
              FAgent.OnChunk := FPrevAgentOnChunk;
              FAgent.OnThinking := FPrevAgentOnThinking;
              FAgent.OnToolCall := FPrevAgentOnToolCall;
              FAgent.OnToolPreview := FPrevAgentOnToolPreview;
              FAgent.OnToolResult := FPrevAgentOnToolResult;
              FAgent.OnFinish := FPrevAgentOnFinish;
              FAgent.OnChatChanged := FPrevAgentOnChatChanged;
              FAgent.OnAskUser := FPrevAgentOnAskUser;
              FAgent.OnSuggestInput := FPrevAgentOnSuggestInput;
              FAgent.OnContextUsage := FPrevAgentOnContextUsage;
              FAgent.OnPlan := FPrevAgentOnPlan;

              // Restore the original tool result logging setting
              FAgent.LogToolResult := FAgentLogToolResult;
              FPrevAgentOnChunk := nil;
              FPrevAgentOnThinking := nil;
              FPrevAgentOnToolCall := nil;
              FPrevAgentOnToolPreview := nil;
              FPrevAgentOnToolResult := nil;
              FPrevAgentOnFinish := nil;
              FPrevAgentOnChatChanged := nil;
              FPrevAgentOnAskUser := nil;
              FPrevAgentOnSuggestInput := nil;
              FPrevAgentOnContextUsage := nil;
              FPrevAgentOnPlan := nil;
              FInThinking := False;
              SetColor(tcDefault);
            end;
          end
          else
            DoAgentExecute(Payload);
        else
          ;
      end;

      UpdateConsoleTitle;
      FCurrentOutputMark := False;

      // Exit after the initial request in one-shot mode
      if FBatchMode or FStartupScript then
      begin
        FRunning := False;
        FStartupScript := False;
      end;
    end;
  finally
    {$IFDEF WINDOWS}
    if InModeSaved then
      SetConsoleMode(InHandle, InMode)
  {$ENDIF}
    ;
  end;
  DoExit(FLastExitCode);
end;

procedure TCustomTermManager.Stop;
begin
  // Stop the active agent before leaving the console loop
  if Assigned(FAgent) and not FAgent.Done then
    FAgent.Cancel;

  FRunning := False;
end;

procedure TCustomTermManager.ReplayChatOutput(const AText: string);
var
  I, J, ColorValue: integer;
  MarkdownEnd: SizeInt;
  {$IFDEF WINDOWS}
  MarkIndex: integer;
  Mark: TTerminalOutputMark;
  Info: TConsoleScreenBufferInfo;
  {$ENDIF}

{$IFDEF WINDOWS}
// Updates saved screen positions when replay reaches an operation boundary
  procedure CaptureOutputMarks(APos: SizeInt);
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
      Exit;

    while MarkIndex < Length(FAgent.ActiveChat.OutputMarks) do
    begin
      Mark := FAgent.ActiveChat.OutputMarks[MarkIndex];

      if Mark.OutputStart > APos then
        Break;

      if Mark.OutputStart = APos then
      begin
        Info := Default(TConsoleScreenBufferInfo);
        if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
          FAgent.ActiveChat.SetOutputMarkScreenPosition(
            MarkIndex, Info.dwCursorPosition.Y, Info.dwCursorPosition.X)
        else
          FAgent.ActiveChat.SetOutputMarkScreenPosition(MarkIndex, -1, -1);
      end;

      Inc(MarkIndex);
    end;
  end;
{$ENDIF}
begin
  I := 1;

  // Restore the initial continuation transcript as Markdown only
  if Copy(AText, 1, Length(rsAgentContinuationStarted)) = rsAgentContinuationStarted then
  begin
    MarkdownEnd := Length(AText);

    // Stop Markdown processing before the first saved operation
    if Assigned(FAgent) and Assigned(FAgent.ActiveChat) and (Length(FAgent.ActiveChat.OutputMarks) > 0) then
      MarkdownEnd := FAgent.ActiveChat.OutputMarks[0].OutputStart;

    if MarkdownEnd < 0 then
      MarkdownEnd := 0
    else if MarkdownEnd > Length(AText) then
      MarkdownEnd := Length(AText);

    // Color markers must remain in the regular replay pipeline
    if MarkdownEnd > 0 then
    begin
      J := Pos(#2, Copy(AText, 1, MarkdownEnd));
      if J > 0 then
        MarkdownEnd := J - 1;
    end;

    if MarkdownEnd > 0 then
    begin
      // Reset pending Markdown state from the previously active chat
      FMarkdownPending := string.Empty;
      FMarkdownFencedCode := False;
      FMarkdownFenceChar := #0;

      ProcessMarkdownChunk(Copy(AText, 1, MarkdownEnd), True);

      // Do not carry Markdown state into terminal operations
      FMarkdownPending := string.Empty;
      FMarkdownFencedCode := False;
      FMarkdownFenceChar := #0;
    end;

    I := MarkdownEnd + 1;
  end;

  {$IFDEF WINDOWS}
  MarkIndex := 0;

  while I <= Length(AText) do
  begin
    CaptureOutputMarks(I - 1);

    if (AText[I] = #2) and (I < Length(AText)) then
    begin
      ColorValue := Ord(AText[I + 1]);
      if ColorValue <= Ord(High(TTermColor)) then
        SetColor(TTermColor(ColorValue));

      Inc(I, 2);
    end
    else
    begin
      J := I;

      // Stop before the next color marker or operation boundary
      while J <= Length(AText) do
      begin
        if AText[J] = #2 then
          Break;

        if Assigned(FAgent) and Assigned(FAgent.ActiveChat) and (MarkIndex < Length(FAgent.ActiveChat.OutputMarks)) and
          (FAgent.ActiveChat.OutputMarks[MarkIndex].OutputStart = J - 1) then
          Break;

        Inc(J);
      end;

      if J > I then
      begin
        WriteText(Copy(AText, I, J - I), False);
        I := J;
      end;
    end;
  end;

  CaptureOutputMarks(Length(AText));
  {$ELSE}
  while I <= Length(AText) do
  begin
    if (AText[I] = #2) and (I < Length(AText)) then
    begin
      ColorValue := Ord(AText[I + 1]);
      if ColorValue <= Ord(High(TTermColor)) then
        SetColor(TTermColor(ColorValue));

      Inc(I, 2);
    end
    else
    begin
      J := I;
      while (J <= Length(AText)) and (AText[J] <> #2) do
        Inc(J);

      WriteText(Copy(AText, I, J - I), False);
      I := J;
    end;
  end;
  {$ENDIF}

  SetColor(tcDefault);
end;

{$IFDEF WINDOWS}

procedure TCustomTermManager.EnsureOutputVisible;
var
  ConsoleHandle: THandle;
  Info: TConsoleScreenBufferInfo;
  Rect: TSmallRect;
  ViewHeight, MaxTop, NewTop: integer;
begin
  ConsoleHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  Info := Default(TConsoleScreenBufferInfo);

  if not GetConsoleScreenBufferInfo(ConsoleHandle, Info) then
    Exit;

  if Info.dwCursorPosition.Y <= Info.srWindow.Bottom then
    Exit;

  Rect := Info.srWindow;
  ViewHeight := Rect.Bottom - Rect.Top + 1;

  if ViewHeight <= 0 then
    Exit;

  MaxTop := Info.dwSize.Y - ViewHeight;
  NewTop := Info.dwCursorPosition.Y - ViewHeight + 1;

  if NewTop < 0 then
    NewTop := 0
  else if NewTop > MaxTop then
    NewTop := MaxTop;

  Rect.Top := NewTop;
  Rect.Bottom := NewTop + ViewHeight - 1;

  SetConsoleWindowInfo(ConsoleHandle, True, Rect);
end;

procedure TCustomTermManager.FlushPendingOutput;
var
  I: integer;
  Item: string;
  Utf8: rawbytestring;
  ConsoleHandle: THandle;
  ScreenInfo: TConsoleScreenBufferInfo;
  SavedColor: TTermColor;
  SavedSuppressChatOutput: boolean;
begin
  if FPendingOutput.Count = 0 then
    Exit;

  ConsoleHandle := GetStdHandle(STD_OUTPUT_HANDLE);
  ScreenInfo := Default(TConsoleScreenBufferInfo);

  if not GetConsoleScreenBufferInfo(ConsoleHandle, ScreenInfo) then
    Exit;

  // Wait until the output cursor is visible again
  if ScreenInfo.dwCursorPosition.Y > ScreenInfo.srWindow.Bottom then
    Exit;

  SavedColor := FCurrentColor;
  SavedSuppressChatOutput := FSuppressChatOutput;

  try
    FSuppressChatOutput := True;

    for I := 0 to FPendingOutput.Count - 1 do
    begin
      Item := FPendingOutput[I];

      if Length(Item) < 2 then
        Continue;

      // Restore the color and output stream used by the original chunk
      SetColor(TTermColor(Ord(Item[1])));
      Utf8 := UTF8Encode(Copy(Item, 3, MaxInt));

      try
        if Item[2] = #1 then
          WriteUtf8ToHandle(GetStdHandle(STD_ERROR_HANDLE), Utf8)
        else
          WriteUtf8ToHandle(ConsoleHandle, Utf8);
      except
        ; // Console may be detached, keep the agent loop alive
      end;
    end;

    FPendingOutput.Clear;
  finally
    SetColor(SavedColor);
    FSuppressChatOutput := SavedSuppressChatOutput;
  end;
end;

procedure TCustomTermManager.UpdateThinkingWindow(const AText: string);
var
  Sanitized: string;
  Info: TConsoleScreenBufferInfo;
  I: SizeInt;
  ByteValue: byte;
  CodePointLength: integer;
  CharWidth: integer;
  VisibleWidth: integer;
  MaxLineWidth: integer;
  CodePoint: string;
begin
  if AText = string.Empty then
    Exit;

  try
    Sanitized := AText;

    if FStripEmoji then
      Sanitized := StripEmojiChars(Sanitized);

    if FStripSpecialChars then
      Sanitized := Sanitized.NormalizeTerminalText;
  except
    Sanitized := AText;
  end;

  // Get the visible console width to prevent automatic line wrapping
  Info := Default(TConsoleScreenBufferInfo);
  VisibleWidth := 0;

  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
    VisibleWidth := Info.srWindow.Right - Info.srWindow.Left + 1;

  if VisibleWidth <= 1 then
    VisibleWidth := 80;

  MaxLineWidth := VisibleWidth - 1;

  if FThinkingLines.Count = 0 then
    FThinkingLines.Add(string.Empty);

  I := 1;

  while I <= Length(Sanitized) do
  begin
    ByteValue := Ord(Sanitized[I]);

    if ByteValue < $80 then
      CodePointLength := 1
    else if (ByteValue and $E0) = $C0 then
      CodePointLength := 2
    else if (ByteValue and $F0) = $E0 then
      CodePointLength := 3
    else if (ByteValue and $F8) = $F0 then
      CodePointLength := 4
    else
      CodePointLength := 1;

    CodePoint := Copy(Sanitized, I, CodePointLength);
    Inc(I, CodePointLength);

    if CodePoint = #13 then
    begin
      FThinkingLines.Add(string.Empty);
      FThinkingCurrentLineWidth := 0;
      FThinkingPreviousCR := True;
    end
    else if CodePoint = #10 then
    begin
      if not FThinkingPreviousCR then
      begin
        FThinkingLines.Add(string.Empty);
        FThinkingCurrentLineWidth := 0;
      end;

      FThinkingPreviousCR := False;
    end
    else
    begin
      FThinkingPreviousCR := False;

      // Count wide Unicode characters as two console columns
      CharWidth := 1;
      if CodePointLength >= 3 then
        CharWidth := 2;

      // Start a new visual line before the console wraps automatically
      if FThinkingCurrentLineWidth + CharWidth > MaxLineWidth then
      begin
        FThinkingLines.Add(string.Empty);
        FThinkingCurrentLineWidth := 0;
      end;

      FThinkingLines[FThinkingLines.Count - 1] :=
        FThinkingLines[FThinkingLines.Count - 1] + CodePoint;

      Inc(FThinkingCurrentLineWidth, CharWidth);
    end;

    while FThinkingLines.Count > THINKING_VISIBLE_LINES do
      FThinkingLines.Delete(0);
  end;

  RenderThinkingWindow;
end;

procedure TCustomTermManager.RenderThinkingWindow;
var
  I: integer;
  OutputText: string;
  Info: TConsoleScreenBufferInfo;
begin
  if FThinkingLines.Count = 0 then
    Exit;

  Info := Default(TConsoleScreenBufferInfo);

  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
  begin
    // Keep thinking output inside its original visible area
    if (Info.dwCursorPosition.Y < Info.srWindow.Top) or ((FThinkingRenderedLines > 0) and
      (Info.dwCursorPosition.Y - FThinkingRenderedLines + 1 < Info.srWindow.Top)) then
      Exit;

    if Info.dwCursorPosition.Y > Info.srWindow.Bottom then
    begin
      // Keep the current viewport while the user is reading history
      if FKeepScrollPosition then
        Exit;

      EnsureOutputVisible;
      FlushPendingOutput;
    end;
  end;

  OutputText := string.Empty;

  // Return to the first previously rendered line
  if FThinkingRenderedLines > 1 then
    OutputText := #27'[' + IntToStr(FThinkingRenderedLines - 1) + 'A';

  for I := 0 to FThinkingLines.Count - 1 do
  begin
    OutputText := OutputText + #13#27'[2K' + FThinkingLines[I];

    if I < FThinkingLines.Count - 1 then
      OutputText := OutputText + #10;
  end;

  ConWriteUtf8(OutputText);
  FThinkingRenderedLines := FThinkingLines.Count;
end;

procedure TCustomTermManager.ClearThinkingWindow;
var
  I: integer;
  OutputText: string;
  Info: TConsoleScreenBufferInfo;
  CanClear: boolean;
begin
  CanClear := False;
  Info := Default(TConsoleScreenBufferInfo);

  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
    CanClear := Info.dwCursorPosition.Y <= Info.srWindow.Bottom;

  if (FThinkingRenderedLines > 0) and CanClear then
  begin
    OutputText := string.Empty;

    // Return to the first thinking line
    if FThinkingRenderedLines > 1 then
      OutputText := #27'[' + IntToStr(FThinkingRenderedLines - 1) + 'A';

    // Clear all temporary lines without emitting line endings
    for I := 0 to FThinkingRenderedLines - 1 do
    begin
      OutputText := OutputText + #13#27'[2K';

      if I < FThinkingRenderedLines - 1 then
        OutputText := OutputText + #27'[1B';
    end;

    // Return to the first cleared line
    if FThinkingRenderedLines > 1 then
      OutputText := OutputText + #27'[' + IntToStr(FThinkingRenderedLines - 1) + 'A';

    ConWriteUtf8(OutputText);
  end;

  FThinkingLines.Clear;
  FThinkingRenderedLines := 0;
  FThinkingCurrentLineWidth := 0;
  FThinkingPreviousCR := False;

  // Synchronize output state after clearing the temporary thinking preview
  FCurrentLineHasText := False;
  FPreviousCharWasCR := False;
  FLastCharWasNewLine := True;
  FLastLineWasBlank := False;
end;

procedure TCustomTermManager.SetColor(AColor: TTermColor);
var
  Attr: word;
  Info: TConsoleScreenBufferInfo;

// Combines background and foreground of a pair into a single attribute
  function PairAttr(const APair: TConsoleColorPair): word;
  begin
    Result := (ColorToAttr(APair.Background) shl 4) or ColorToAttr(APair.Foreground);
  end;

begin
  FCurrentColor := AColor;

  // Store color changes as control markers for chat history replay
  AppendChatOutput(#2 + Chr(Ord(AColor)));
  Info := Default(TConsoleScreenBufferInfo);

  if not FColorOutput then
    Exit;

  // Preserve the original console background before applying prompt colors
  if (AColor = tcPromptInput) and not FDefaultConsoleAttrCaptured then
    if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
    begin
      FDefaultConsoleAttr := Info.wAttributes;
      FDefaultConsoleAttrCaptured := True;
    end;

  case AColor of
    tcDim: Attr := ColorToAttr(FColors.ThinkingText);
    tcWelcome: Attr := PairAttr(FColors.WelcomeBadge);
    tcThinkingBadge: Attr := PairAttr(FColors.ThinkingBadge);
    tcToolBadge: Attr := PairAttr(FColors.ToolOutput.ToolBadge);
    tcToolKey: Attr := ColorToAttr(FColors.ToolOutput.Key);
    tcToolValue: Attr := ColorToAttr(FColors.ToolOutput.Value);
    tcToolString: Attr := ColorToAttr(FColors.ToolOutput.StringValue);
    tcToolContent: Attr := ColorToAttr(FColors.ToolOutput.Content);
    tcToolReadOp: Attr := PairAttr(FColors.ToolOutput.ToolReadOp);
    tcToolWriteOp: Attr := PairAttr(FColors.ToolOutput.ToolWriteOp);
    tcPreviewAdded: Attr := PairAttr(FColors.ToolOutput.PreviewAdded);
    tcPreviewRemoved: Attr := PairAttr(FColors.ToolOutput.PreviewRemoved);
    tcPreviewLineNumber: Attr := PairAttr(FColors.ToolOutput.PreviewLineNumber);
    tcPreviewAddedMarker: Attr := PairAttr(FColors.ToolOutput.PreviewAddedMarker);
    tcPreviewRemovedMarker: Attr := PairAttr(FColors.ToolOutput.PreviewRemovedMarker);
    tcPreviewText: Attr := ColorToAttr(FColors.ToolOutput.PreviewText);
    tcErrorBadge: Attr := PairAttr(FColors.ErrorBadge);
    tcWarnBadge: Attr := PairAttr(FColors.WarnBadge);
    tcAgentDone: Attr := PairAttr(FColors.AgentDoneBadge);
    tcPromptInput: Attr := PairAttr(FColors.PromptInput);
    tcLog: Attr := PairAttr(FColors.Log);
    tcPlanBadge: Attr := PairAttr(FColors.PlanBadge);
    tcPlanText: Attr := ColorToAttr(FColors.PlanText);
    tcPlanCompleted: Attr := ColorToAttr(FColors.PlanCompleted);
    tcMarkdownMarker: Attr := ColorToAttr(FColors.Markdown.Marker);
    tcMarkdownBold: Attr := ColorToAttr(FColors.Markdown.Bold);
    tcMarkdownItalic: Attr := ColorToAttr(FColors.Markdown.Italic);
    tcMarkdownStrike: Attr := ColorToAttr(FColors.Markdown.Strikethrough);
    tcMarkdownCode: Attr := ColorToAttr(FColors.Markdown.InlineCode);
    tcMarkdownHighlight: Attr := ColorToAttr(FColors.Markdown.Highlight);
    tcMarkdownHeading: Attr := ColorToAttr(FColors.Markdown.Heading);
    tcMarkdownQuote: Attr := ColorToAttr(FColors.Markdown.Quote);
    tcMarkdownList: Attr := ColorToAttr(FColors.Markdown.ListMarker);
    tcMarkdownLinkText: Attr := ColorToAttr(FColors.Markdown.LinkText);
    tcMarkdownLinkUrl: Attr := ColorToAttr(FColors.Markdown.LinkUrl);
    tcMarkdownFencedCode: Attr := ColorToAttr(FColors.Markdown.FencedCode);
    tcDefault:
      if FDefaultConsoleAttrCaptured then
        Attr := (FDefaultConsoleAttr and $F0) or ColorToAttr(FColors.DefaultText)
      else
        Attr := ColorToAttr(FColors.DefaultText);
    else
      Attr := ColorToAttr(FColors.DefaultText);
  end;
  SetConsoleColor(Attr);
end;

function TCustomTermManager.CheckAndConsumeCancel: boolean;
var
  EscPressed: boolean;
  ResumeKey: word;
  MouseResume: boolean;
  CurrentTick: QWord;
  SavedColor: TTermColor;
  SavedSuppressChatOutput: boolean;
  ConsoleHandle: THandle;
  ConsoleWindow, ForegroundWindow, TerminalWindow: HWND;
  Info: TConsoleScreenBufferInfo;
  Rect: SMALL_RECT;
  ViewHeight, MaxTop, NewTop: integer;
begin
  Result := False;

  // Let the question input handler process Escape
  if FAskUserInput then
  begin
    FEscPending := False;
    Exit;
  end;

  // Ignore cancellation keys while another window is active
  ConsoleWindow := GetConsoleWindow;
  ForegroundWindow := GetForegroundWindow;
  TerminalWindow := GetAncestor(ConsoleWindow, GA_ROOTOWNER);

  if (ForegroundWindow <> ConsoleWindow) and ((TerminalWindow = 0) or (ForegroundWindow <> TerminalWindow)) then
  begin
    ClearCancelKeyState;
    FEscPending := False;
    Exit;
  end;

  // Return to the current output position while streaming
  ResumeKey := 0;
  if FKeepScrollPosition then
  begin
    ConsoleHandle := GetStdHandle(STD_OUTPUT_HANDLE);
    Info := Default(TConsoleScreenBufferInfo);

    // Only consume resume keys when the output cursor is outside the viewport
    if GetConsoleScreenBufferInfo(ConsoleHandle, Info) and (Info.dwCursorPosition.Y > Info.srWindow.Bottom) then
    begin
      if (GetAsyncKeyState(VK_RETURN) and $0001) <> 0 then
        ResumeKey := VK_RETURN
      else if (GetAsyncKeyState(VK_DOWN) and $0001) <> 0 then
        ResumeKey := VK_DOWN;

      MouseResume := (GetAsyncKeyState(VK_RBUTTON) and $8000) <> 0;

      if (ResumeKey <> 0) or MouseResume then
      begin
        if ResumeKey <> 0 then
          FScrollResumeKey := ResumeKey;

        Rect := Info.srWindow;
        ViewHeight := Rect.Bottom - Rect.Top + 1;

        if ViewHeight > 0 then
        begin
          MaxTop := Info.dwSize.Y - ViewHeight;
          NewTop := Info.dwCursorPosition.Y - ViewHeight + 1;

          if NewTop < 0 then
            NewTop := 0
          else if NewTop > MaxTop then
            NewTop := MaxTop;

          Rect.Top := NewTop;
          Rect.Bottom := NewTop + ViewHeight - 1;

          SetConsoleWindowInfo(ConsoleHandle, True, Rect);

          // Flush output that was deferred while scrolling
          FlushPendingOutput;
        end;
      end;
    end;
  end;

  // Detect Esc without touching the console input queue
  EscPressed := (GetAsyncKeyState(VK_ESCAPE) and $0001) <> 0;

  if not EscPressed then
    Exit;

  if FEscDelay <= 0 then
  begin
    FEscPending := False;
    Exit(True);
  end;

  CurrentTick := GetTickCount64;

  if FEscPending and (CurrentTick - FEscTick <= QWord(FEscDelay)) then
  begin
    FEscPending := False;
    Exit(True);
  end;

  FEscPending := True;
  FEscTick := CurrentTick;

  // Warn that a second Esc press is required
  if not FShowThinking then
    ClearThinkingWindow;

  SavedColor := FCurrentColor;
  SavedSuppressChatOutput := FSuppressChatOutput;
  try
    FSuppressChatOutput := True;
    DoOutput(LineEnding, False);
    SetColor(tcWarnBadge);
    DoOutput(rsTermPressEscToCancel, False);
    SetColor(SavedColor);
    DoOutput(LineEnding, False);
  finally
    FSuppressChatOutput := SavedSuppressChatOutput;
  end;
end;

function TCustomTermManager.ReadLine: string;
var
  Handle: THandle;
  Rec, NextRec: INPUT_RECORD;
  N: DWORD = 0;
  PendingEvents: DWORD;
  NeedRedraw: boolean;
  Line, PromptText: rawbytestring;
  CursorPos, HistIndex, PromptRow, PromptCol: integer;
  PreferredVisualCol: integer;
  PreferredVisualColValid: boolean;
  CursorAtWrapEnd: boolean;
  WasAtStart: boolean;
  ScreenInfo: TConsoleScreenBufferInfo;
  C: widechar;
  Wide: unicodestring;
  TypedInput: rawbytestring;
  PendingHighSurrogate: widechar;
  LastRedrawRows: integer;
  LastCursorRowOffset: integer;
  HasMore, IsModifier, ShiftPressed, CtrlPressed, AltPressed: boolean;
  SelAnchor, SelStart, SelEnd: integer;
  HasSelection: boolean;
  MessageNavIndex: integer;
  DefaultAttr: word;
  ExitWarningRow: integer;
  WaitTimeout, WaitResult: DWORD;
  Elapsed: QWord;
  PowerShellPrefixTick, PowerShellLastInputTick: QWord;

// Saves the cursor position where the current prompt begins
  procedure CapturePromptPosition;
  var
    Info: TConsoleScreenBufferInfo;
  begin
    FPendingScreenRow := -1;
    FPendingScreenCol := -1;

    Info := Default(TConsoleScreenBufferInfo);
    if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
    begin
      FPendingScreenRow := Info.dwCursorPosition.Y;
      FPendingScreenCol := Info.dwCursorPosition.X;
    end;
  end;

  // Scrolls the console viewport without moving the input cursor
  procedure ScrollOutput(ADirection: integer);
  var
    Info: TConsoleScreenBufferInfo;
    Rect: SMALL_RECT;
    ViewHeight, MaxTop, NewTop: integer;
  begin
    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;

    Rect := Info.srWindow;
    ViewHeight := Rect.Bottom - Rect.Top + 1;
    if ViewHeight <= 0 then
      Exit;

    MaxTop := Info.dwSize.Y - ViewHeight;
    if MaxTop < 0 then
      MaxTop := 0;

    // Keep the input prompt inside the viewport
    NewTop := PromptRow + LastRedrawRows - ViewHeight - 1;
    if NewTop < 0 then
      NewTop := 0;
    if MaxTop > NewTop then
      MaxTop := NewTop;

    case ADirection of
      -2: NewTop := 0;
      2:
      begin
        // Place the current prompt near the middle of the viewport
        NewTop := Info.dwCursorPosition.Y - ViewHeight div 2;
      end;
      -3: NewTop := Rect.Top - 1;
      3: NewTop := Rect.Top + 1;
      -1: NewTop := Rect.Top - ViewHeight;
      1: NewTop := Rect.Top + ViewHeight;
      else
        Exit;
    end;

    if NewTop < 0 then
      NewTop := 0
    else if NewTop > MaxTop then
      NewTop := MaxTop;

    Rect.Top := NewTop;
    Rect.Bottom := NewTop + ViewHeight - 1;

    SetConsoleWindowInfo(GetStdHandle(STD_OUTPUT_HANDLE), True, Rect);

    // Flush deferred output when the viewport reaches the output cursor
    FlushPendingOutput;
  end;

  // Moves the viewport to the previous or next user message
  procedure NavigateMessage(ADirection: integer);
  var
    Info: TConsoleScreenBufferInfo;
    Rect: SMALL_RECT;
    Mark: TTerminalOutputMark;
    ViewHeight, MaxTop, NewTop, MarksCount: integer;
    TargetIndex: integer;
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
      Exit;

    MarksCount := Length(FAgent.ActiveChat.OutputMarks);

    // The position after the last message represents the input prompt
    if ADirection < 0 then
    begin
      TargetIndex := MessageNavIndex;

      if TargetIndex > MarksCount then
        TargetIndex := MarksCount;

      Dec(TargetIndex);

      while TargetIndex >= 0 do
      begin
        Mark := FAgent.ActiveChat.OutputMarks[TargetIndex];
        if Mark.ScreenRow >= 0 then
          Break;
        Dec(TargetIndex);
      end;

      if TargetIndex < 0 then
        Exit;
    end
    else
    begin
      TargetIndex := MessageNavIndex + 1;

      while TargetIndex < MarksCount do
      begin
        Mark := FAgent.ActiveChat.OutputMarks[TargetIndex];
        if Mark.ScreenRow >= 0 then
          Break;
        Inc(TargetIndex);
      end;

      // Move to the input prompt after the last available message
      if TargetIndex >= MarksCount then
        TargetIndex := MarksCount;
    end;

    MessageNavIndex := TargetIndex;

    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;

    Rect := Info.srWindow;
    ViewHeight := Rect.Bottom - Rect.Top + 1;
    if ViewHeight <= 0 then
      Exit;

    MaxTop := Info.dwSize.Y - ViewHeight;
    if MaxTop < 0 then
      MaxTop := 0;

    // Keep the input prompt inside the viewport
    NewTop := PromptRow + LastRedrawRows - ViewHeight - 1;
    if NewTop < 0 then
      NewTop := 0;
    if MaxTop > NewTop then
      MaxTop := NewTop;

    if MessageNavIndex >= MarksCount then
      // Return to the input prompt after the last message
      NewTop := MaxTop
    else
    begin
      Mark := FAgent.ActiveChat.OutputMarks[MessageNavIndex];
      NewTop := Mark.ScreenRow - ViewHeight div 2;

      if NewTop < 0 then
        NewTop := 0
      else if NewTop > MaxTop then
        NewTop := MaxTop;
    end;

    Rect.Top := NewTop;
    Rect.Bottom := NewTop + ViewHeight - 1;
    SetConsoleWindowInfo(GetStdHandle(STD_OUTPUT_HANDLE), True, Rect);
  end;

  // Splits text into lines, preserving trailing empty line after a line break
  function SplitLines(const S: rawbytestring): TStringList;
  var
    I, Start: integer;
  begin
    Result := TStringList.Create;
    Start := 1;
    I := 1;
    while I <= Length(S) do
    begin
      if S[I] = #13 then
      begin
        Result.Add(Copy(S, Start, I - Start));
        if (I < Length(S)) and (S[I + 1] = #10) then
          Inc(I, 2)
        else
          Inc(I);
        Start := I;
      end
      else if S[I] = #10 then
      begin
        Result.Add(Copy(S, Start, I - Start));
        Inc(I);
        Start := I;
      end
      else
        Inc(I);
    end;
    Result.Add(Copy(S, Start, MaxInt));
  end;

  // Recomputes normalized selection bounds from anchor and cursor position
  procedure UpdateSelection;
  begin
    HasSelection := (SelAnchor >= 0) and (SelAnchor <> CursorPos);
    if HasSelection then
    begin
      if SelAnchor < CursorPos then
      begin
        SelStart := SelAnchor;
        SelEnd := CursorPos;
      end
      else
      begin
        SelStart := CursorPos;
        SelEnd := SelAnchor;
      end;
    end
    else
    begin
      SelStart := 0;
      SelEnd := 0;
    end;
  end;

  // Resets the current text selection state
  procedure ClearSelection;
  begin
    SelAnchor := -1;
    HasSelection := False;
    SelStart := 0;
    SelEnd := 0;
  end;

  // Copies UTF-8 text to the Windows clipboard as CF_UNICODETEXT
  procedure CopyTextToClipboard(AText: rawbytestring);
  var
    SelWide: unicodestring;
    hData: THandle;
    P: Pointer;
    Size, SelLen: SizeInt;
  begin
    SetCodePage(AText, CP_UTF8, False);
    SelWide := UTF8Decode(AText);
    SelLen := Length(SelWide);
    if not OpenClipboard(0) then
      Exit;
    try
      EmptyClipboard;
      Size := (SelLen + 1) * SizeOf(widechar);
      hData := GlobalAlloc(GMEM_MOVEABLE or GMEM_ZEROINIT, Size);
      if hData = 0 then
        Exit;
      P := GlobalLock(hData);
      if P = nil then
      begin
        GlobalFree(hData);
        Exit;
      end;
      if SelLen > 0 then
        Move(SelWide[1], P^, SelLen * SizeOf(widechar));
      pwidechar(P)[SelLen] := #0;
      GlobalUnlock(hData);
      if SetClipboardData(CF_UNICODETEXT, hData) = 0 then
        GlobalFree(hData);
    finally
      CloseClipboard;
    end;
  end;

  // Copies the selected input range to the clipboard
  procedure CopySelectionToClipboard;
  var
    SelText: rawbytestring;
  begin
    if not HasSelection then
      Exit;
    SelText := Copy(Line, SelStart + 1, SelEnd - SelStart);
    CopyTextToClipboard(SelText);
  end;

  // Copies the active chat output without internal color markers
  procedure CopyChatToClipboard;
  var
    ChatText: rawbytestring;
    I: integer;
  begin
    if not Assigned(FAgent) or not Assigned(FAgent.ActiveChat) then
      Exit;

    ChatText := FAgent.ActiveChat.TerminalOutput;
    I := 1;
    while I <= Length(ChatText) do
    begin
      if ChatText[I] = #2 then
        Delete(ChatText, I, 2)
      else
        Inc(I);
    end;

    CopyTextToClipboard(ChatText);
  end;

  // Reads clipboard text as a Unicode string, returns empty when clipboard has no text
  function ReadClipboardText: unicodestring;
  var
    hData: THandle;
    P: Pointer;
  begin
    Result := '';
    if not IsClipboardFormatAvailable(CF_UNICODETEXT) then
      Exit;
    if not OpenClipboard(0) then
      Exit;
    try
      hData := GetClipboardData(CF_UNICODETEXT);
      if hData = 0 then
        Exit;
      P := GlobalLock(hData);
      if P = nil then
        Exit;
      try
        Result := pwidechar(P);
      finally
        GlobalUnlock(hData);
      end;
    finally
      CloseClipboard;
    end;
  end;

  // Normalizes line endings to CRLF and inserts clipboard text at cursor
  procedure PasteText(const AText: unicodestring);
  var
    Utf8: rawbytestring;
  begin
    if Length(AText) = 0 then
      Exit;
    Utf8 := UTF8Encode(AText);
    SetCodePage(Utf8, CP_UTF8, False);
    // Normalize all line ending variants to Windows CRLF
    Utf8 := StringReplace(Utf8, #13#10, #10, [rfReplaceAll]);
    Utf8 := StringReplace(Utf8, #13, #10, [rfReplaceAll]);
    Utf8 := StringReplace(Utf8, #10, #13#10, [rfReplaceAll]);
    if HasSelection then
    begin
      if SelStart = 0 then
        FPowerShellPrefixEntered := False;

      Delete(Line, SelStart + 1, SelEnd - SelStart);
      CursorPos := SelStart;
      ClearSelection;
    end
    else if CursorPos = 0 then
      FPowerShellPrefixEntered := False;

    Insert(Utf8, Line, CursorPos + 1);
    SetCodePage(Line, CP_UTF8, False);
    Inc(CursorPos, Length(Utf8));
  end;

  // Moves cursor vertically within logical lines, returns False at edges
  function MoveCursorVertical(ADelta: integer): boolean;
  var
    I, Idx, LineStart, TargetStart, TargetLen, Col: integer;
    TargetPos, TargetBytePos: integer;
    Lines: TStringList;
  begin
    Result := False;
    if Pos(LineEnding, Line) = 0 then
      Exit;
    Lines := SplitLines(Line);
    try
      if Lines.Count < 2 then
        Exit;
      Idx := -1;
      LineStart := 0;
      for I := 0 to Lines.Count - 1 do
      begin
        if (CursorPos >= LineStart) and (CursorPos <= LineStart + Length(Lines[I])) then
        begin
          Idx := I;
          Break;
        end;
        LineStart := LineStart + Length(Lines[I]) + 2;
      end;
      if Idx < 0 then
        Exit;
      if (Idx + ADelta < 0) or (Idx + ADelta >= Lines.Count) then
        Exit;
      TargetStart := 0;
      for I := 0 to Idx + ADelta - 1 do
        Inc(TargetStart, Length(Lines[I]) + 2);
      Col := Copy(Lines[Idx], 1, CursorPos - LineStart).Utf8CharCount;
      TargetLen := Lines[Idx + ADelta].Utf8CharCount;
      if Col > TargetLen then
        Col := TargetLen;
      TargetPos := 1;
      TargetBytePos := 0;
      for I := 1 to Col do
      begin
        TargetBytePos := Lines[Idx + ADelta].Utf8NextPos(TargetPos) - 1;
        TargetPos := TargetBytePos + 1;
      end;
      CursorPos := TargetStart + TargetBytePos;
      Result := True;
    finally
      Lines.Free;
    end;
  end;

  // Moves cursor vertically within a visually wrapped line
  function MoveCursorWrapped(ADelta: integer): boolean;
  var
    Info: TConsoleScreenBufferInfo;
    Width, CharCol, TotalChars, CurrentRow, CurrentCol: integer;
    TargetRow, TargetCharCol, TargetBytePos, I: integer;
  begin
    Result := False;
    if (Length(Line) = 0) or (Pos(LineEnding, Line) > 0) then
      Exit;
    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;
    Width := Info.dwSize.X;
    if Width <= 0 then
      Exit;
    CharCol := Copy(Line, 1, CursorPos).Utf8CharCount;
    TotalChars := Line.Utf8CharCount;
    CurrentRow := (PromptCol + CharCol) div Width;
    CurrentCol := (PromptCol + CharCol) mod Width;
    TargetRow := CurrentRow + ADelta;
    if TargetRow < 0 then
      Exit;
    // Do not move beyond the last visual row
    if TargetRow > (PromptCol + TotalChars - 1) div Width then
      Exit;
    TargetCharCol := TargetRow * Width + CurrentCol - PromptCol;
    if TargetCharCol < 0 then
      TargetCharCol := 0;
    if TargetCharCol > TotalChars then
      TargetCharCol := TotalChars;
    TargetBytePos := 0;
    I := 0;
    while (I < TargetCharCol) and (TargetBytePos < Length(Line)) do
    begin
      TargetBytePos := Line.Utf8NextPos(TargetBytePos + 1) - 1;
      Inc(I);
    end;
    CursorPos := TargetBytePos;
    Result := True;
  end;

  // Moves cursor between visual lines, including explicit and automatic wrapping
  function MoveCursorVisual(ADelta: integer): boolean;
  type
    TVisualRow = record
    StartPos: integer;
    EndPos: integer;
    StartCol: integer;
  end;
    TVisualRows = array of TVisualRow;
  var
    Info: TConsoleScreenBufferInfo;
    Rows: TVisualRows;
    I, NextPos, Width, Col, RowIndex: integer;
    TargetCol, TargetPos, TargetCharCount, CharCount: integer;
    RowCount: integer;
  begin
    Result := False;
    if (Length(Line) = 0) or (ADelta = 0) then
      Exit;

    Rows := Default(TVisualRows);
    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;

    Width := Info.dwSize.X;
    if Width <= 0 then
      Exit;

    // Build visual rows using UTF-8 character boundaries
    SetLength(Rows, 1);
    Rows[0].StartPos := 0;
    Rows[0].EndPos := Length(Line);
    Rows[0].StartCol := PromptCol;
    RowCount := 1;
    Col := PromptCol;
    I := 1;

    while I <= Length(Line) do
    begin
      // Handle explicit line endings
      if Line[I] in [#10, #13] then
      begin
        Rows[RowCount - 1].EndPos := I - 1;

        if (Line[I] = #13) and (I < Length(Line)) and (Line[I + 1] = #10) then
          Inc(I, 2)
        else
          Inc(I);

        SetLength(Rows, RowCount + 1);
        Rows[RowCount].StartPos := I - 1;
        Rows[RowCount].EndPos := Length(Line);
        Rows[RowCount].StartCol := 0;
        Inc(RowCount);
        Col := 0;
        Continue;
      end;

      NextPos := Line.Utf8NextPos(I);
      Inc(Col);

      // Start a new visual row when the console width is reached
      if Col >= Width then
      begin
        Rows[RowCount - 1].EndPos := NextPos - 1;

        SetLength(Rows, RowCount + 1);
        Rows[RowCount].StartPos := NextPos - 1;
        Rows[RowCount].EndPos := Length(Line);
        Rows[RowCount].StartCol := 0;
        Inc(RowCount);
        Col := 0;
      end;

      I := NextPos;
    end;

    // Resolve shared wrap boundaries using cursor affinity
    RowIndex := -1;
    for I := 0 to RowCount - 1 do
      if (CursorPos >= Rows[I].StartPos) and (CursorPos <= Rows[I].EndPos) then
      begin
        if (RowIndex < 0) or not CursorAtWrapEnd then
          RowIndex := I;
      end;

    if RowIndex < 0 then
      Exit;

    TargetCharCount := RowIndex + ADelta;
    if (TargetCharCount < 0) or (TargetCharCount >= RowCount) then
      Exit;

    // Preserve the physical screen column across consecutive vertical moves
    if not PreferredVisualColValid then
    begin
      PreferredVisualCol := Rows[RowIndex].StartCol + Copy(Line, Rows[RowIndex].StartPos + 1, CursorPos -
        Rows[RowIndex].StartPos).Utf8CharCount;
      PreferredVisualColValid := True;
    end;

    TargetCol := PreferredVisualCol - Rows[TargetCharCount].StartCol;
    if TargetCol < 0 then
      TargetCol := 0;

    // Find the corresponding UTF-8 byte position in the target row
    TargetPos := Rows[TargetCharCount].StartPos;
    CharCount := 0;

    while (CharCount < TargetCol) and (TargetPos < Rows[TargetCharCount].EndPos) do
    begin
      NextPos := Line.Utf8NextPos(TargetPos + 1);
      if NextPos - 1 > Rows[TargetCharCount].EndPos then
        Break;

      TargetPos := NextPos - 1;
      Inc(CharCount);
    end;

    CursorPos := TargetPos;

    // Preserve whether the target position is the end of a wrapped row
    CursorAtWrapEnd := (TargetCharCount < RowCount - 1) and (CursorPos = Rows[TargetCharCount].EndPos) and
      (Rows[TargetCharCount].EndPos = Rows[TargetCharCount + 1].StartPos);

    Result := True;
  end;

  // Inserts a UTF-8 char at the cursor, replacing the selection when active
  procedure InsertTypedChar(const AUtf8: rawbytestring);
  var
    OldLen: integer;
  begin
    if HasSelection then
    begin
      if SelStart = 0 then
        FPowerShellPrefixEntered := False;

      Delete(Line, SelStart + 1, SelEnd - SelStart);
      CursorPos := SelStart;
      ClearSelection;
    end;

    // Track a manually entered PowerShell prefix at the first position
    if CursorPos = 0 then
    begin
      FPowerShellPrefixEntered := AUtf8 = '#';
      if FPowerShellPrefixEntered then
      begin
        PowerShellPrefixTick := GetTickCount64;
        PowerShellLastInputTick := PowerShellPrefixTick;
      end;
    end
    else if FPowerShellPrefixEntered then
      PowerShellLastInputTick := GetTickCount64;

    OldLen := Length(Line);
    Insert(AUtf8, Line, CursorPos + 1);
    SetCodePage(Line, CP_UTF8, False);
    Inc(CursorPos, Length(Line) - OldLen);
  end;

  // Returns byte offset of the start of the logical line containing APos
  function FindLineStart(APos: integer): integer;
  var
    I: integer;
  begin
    I := APos;
    while I > 0 do
    begin
      if (Line[I] = #10) or (Line[I] = #13) then
        Exit(I);
      Dec(I);
    end;
    Result := 0;
  end;

  // Moves the cursor to the beginning or end of the input text
  procedure PositionInputCursor(AToEnd: boolean);
  begin
    if AToEnd then
      CursorPos := Length(Line)
    else
      CursorPos := 0;

    CursorAtWrapEnd := False;
    ClearSelection;
  end;

  // Returns byte offset of the end of the logical line containing APos
  function FindLineEnd(APos: integer): integer;
  var
    I: integer;
  begin
    I := APos + 1;
    while I <= Length(Line) do
    begin
      if (Line[I] = #10) or (Line[I] = #13) then
        Exit(I - 1);
      Inc(I);
    end;
    Result := Length(Line);
  end;

  // Returns the start or end byte offset of the visual line containing APos
  function FindVisualLineBoundary(APos: integer; AToEnd: boolean): integer;
  type
    TVisualRow = record
    StartPos: integer;
    EndPos: integer;
    StartCol: integer;
  end;
    TVisualRows = array of TVisualRow;
  var
    Info: TConsoleScreenBufferInfo;
    Rows: TVisualRows;
    I, NextPos, Width, Col, RowIndex, RowCount: integer;
  begin
    Result := APos;
    Rows := Default(TVisualRows);
    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;

    Width := Info.dwSize.X;
    if Width <= 0 then
      Exit;

    // Build visual rows using UTF-8 character boundaries
    SetLength(Rows, 1);
    Rows[0].StartPos := 0;
    Rows[0].EndPos := Length(Line);
    Rows[0].StartCol := PromptCol;
    RowCount := 1;
    Col := PromptCol;
    I := 1;

    while I <= Length(Line) do
    begin
      // Handle explicit line endings
      if Line[I] in [#10, #13] then
      begin
        Rows[RowCount - 1].EndPos := I - 1;

        if (Line[I] = #13) and (I < Length(Line)) and (Line[I + 1] = #10) then
          Inc(I, 2)
        else
          Inc(I);

        SetLength(Rows, RowCount + 1);
        Rows[RowCount].StartPos := I - 1;
        Rows[RowCount].EndPos := Length(Line);
        Rows[RowCount].StartCol := 0;
        Inc(RowCount);
        Col := 0;
        Continue;
      end;

      NextPos := Line.Utf8NextPos(I);
      Inc(Col);

      // Start a new visual row when the console width is reached
      if Col >= Width then
      begin
        Rows[RowCount - 1].EndPos := NextPos - 1;

        SetLength(Rows, RowCount + 1);
        Rows[RowCount].StartPos := NextPos - 1;
        Rows[RowCount].EndPos := Length(Line);
        Rows[RowCount].StartCol := 0;
        Inc(RowCount);
        Col := 0;
      end;

      I := NextPos;
    end;

    // Resolve shared wrap boundaries using cursor affinity
    RowIndex := -1;
    for I := 0 to RowCount - 1 do
      if (APos >= Rows[I].StartPos) and (APos <= Rows[I].EndPos) then
      begin
        if (RowIndex < 0) or not CursorAtWrapEnd then
          RowIndex := I;
      end;

    if RowIndex < 0 then
      Exit;

    if AToEnd then
    begin
      Result := Rows[RowIndex].EndPos;

      // Remember when the cursor is at the end of a wrapped visual row
      CursorAtWrapEnd := (RowIndex < RowCount - 1) and (Rows[RowIndex].EndPos = Rows[RowIndex + 1].StartPos);
    end
    else
    begin
      Result := Rows[RowIndex].StartPos;
      CursorAtWrapEnd := False;
    end;
  end;

  // Saves the current input buffer into the active chat
  procedure SavePromptDraft;
  begin
    if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      FAgent.ActiveChat.PromptDraft := string(Line);
  end;

  // Reset the input buffer and redraw the prompt
  procedure ResetInput;
  begin
    Line := string.Empty;
    CursorPos := 0;
    CursorAtWrapEnd := False;
    HistIndex := FHistory.Count;
    ClearSelection;

    PromptText := GetPromptText;
    CapturePromptPosition;
    SetColor(tcPromptInput);
    ConWriteUtf8(PromptText);
    FLastCharWasNewLine := False;
    FPowerShellPrefixEntered := False;
    PromptRow := ConWhereY;
    ScreenInfo := Default(TConsoleScreenBufferInfo);
    PromptCol := 0;
    if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
      PromptCol := ScreenInfo.dwCursorPosition.X;
    LastRedrawRows := 1;
  end;

  // Displays the exit warning in the prompt line where the input cursor is
  procedure ShowExitWarning;
  var
    Info: TConsoleScreenBufferInfo;
    SavedCursorX, SavedCursorY: integer;
    SavedColor: TTermColor;
    SavedSuppressChatOutput: boolean;
    WarningText: unicodestring;
    Written: DWORD = 0;
  begin
    Info := Default(TConsoleScreenBufferInfo);
    if not GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info) then
      Exit;

    SavedCursorX := Info.dwCursorPosition.X + 1;
    SavedCursorY := Info.dwCursorPosition.Y + 1;

    SavedColor := FCurrentColor;
    SavedSuppressChatOutput := FSuppressChatOutput;

    try
      FSuppressChatOutput := True;

      // Write the warning starting at the input cursor, preserving the prompt
      // and input text before the cursor; the tail of the line is cleared first
      ConGotoXY(SavedCursorX, SavedCursorY);
      ConClearLineFromCursor;
      ConGotoXY(SavedCursorX, SavedCursorY);
      SetColor(tcWarnBadge);

      if FAskUserInput then
        WarningText := 'Press Esc again to cancel the question'
      else
        WarningText := 'Press Esc again to exit';

      WriteConsoleW(
        GetStdHandle(STD_OUTPUT_HANDLE),
        pwidechar(WarningText),
        Length(WarningText),
        Written,
        nil
        );

      ExitWarningRow := SavedCursorY;
    finally
      SetColor(SavedColor);
      FSuppressChatOutput := SavedSuppressChatOutput;
      ConGotoXY(SavedCursorX, SavedCursorY);
    end;
  end;

  // Removes the exit warning; the prompt is restored by the next Redraw
  procedure ClearExitWarning;
  begin
    if ExitWarningRow < 1 then
      Exit;
    ExitWarningRow := -1;
  end;

  // Redraws prompt and content, tracks visual wrapping and selection highlight
  procedure Redraw;
  var
    I, J, J2, LenS, GlobalPos, LineStart: integer;
    S: rawbytestring;
    Lines: TStringList;
    Info: CONSOLE_SCREEN_BUFFER_INFO;
    NormalAttr, InvAttr: word;
    IsSel, PrevIsSel: boolean;
    CurRow, CurCol, NewRows: integer;
    PromptBufferRow, CurrentRowOffset: integer;
    BeforeY, BeforeX: integer;
    ExpectedAdvance: integer;
    CursorSaved: boolean;
  begin
    HideConsoleCursor;

    // Return to the prompt using relative cursor movement
    ConWriteUtf8(#13);
    if LastCursorRowOffset > 0 then
      ConWriteUtf8(#27'[' + IntToStr(LastCursorRowOffset) + 'A');

    Info := Default(CONSOLE_SCREEN_BUFFER_INFO);
    GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
    PromptBufferRow := Info.dwCursorPosition.Y;

    NormalAttr := Info.wAttributes;
    // Swap foreground and background to build the selection highlight
    InvAttr := ((NormalAttr and $0F) shl 4) or ((NormalAttr and $F0) shr 4);

    Lines := SplitLines(Line);
    try
      ConWriteUtf8(#13);
      CapturePromptPosition;
      CursorSaved := False;
      CurRow := 1;
      CurCol := 1;
      LineStart := 1;

      for I := 0 to Lines.Count - 1 do
      begin
        if I = 0 then
          ConWriteUtf8(PromptText);
        S := Lines[I];
        LenS := Length(S);

        if HasSelection then
        begin
          // Slow path: char by char so attribute can change at boundaries
          PrevIsSel := False;
          J := 1;
          while J <= LenS do
          begin
            GlobalPos := LineStart - 1 + (J - 1);
            IsSel := (GlobalPos >= SelStart) and (GlobalPos < SelEnd);
            if IsSel <> PrevIsSel then
            begin
              if IsSel then
                SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), InvAttr)
              else
                SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), NormalAttr);
              PrevIsSel := IsSel;
            end;
            if (not CursorSaved) and (CursorPos = GlobalPos) then
            begin
              GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);

              // Move to the next row when the cursor is at a soft-wrap boundary
              if (Info.dwCursorPosition.X = Info.dwSize.X - 1) and not CursorAtWrapEnd then
              begin
                CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 2;
                CurCol := 1;
              end
              else
              begin
                CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 1;
                CurCol := Info.dwCursorPosition.X + 1;
              end;

              CursorSaved := True;
            end;
            J2 := S.Utf8NextPos(J);
            ConWriteUtf8(Copy(S, J, J2 - J));
            J := J2;
          end;
          if PrevIsSel then
            SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), NormalAttr);
        end
        else
        begin
          // Fast path: split around cursor byte offset and capture between
          J := CursorPos - (LineStart - 1);
          if (not CursorSaved) and (J >= 0) and (J <= LenS) then
          begin
            if J > 0 then
            begin
              // Save position and write first chunk, detect scroll from
              // soft-wrap that can stale PromptBufferRow
              GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
              BeforeY := Info.dwCursorPosition.Y;
              BeforeX := Info.dwCursorPosition.X;
              ConWriteUtf8(Copy(S, 1, J));
              GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
              ExpectedAdvance := (BeforeX + Copy(S, 1, J).Utf8CharCount - 1) div Info.dwSize.X;
              if (Info.dwCursorPosition.Y - BeforeY) < ExpectedAdvance then
                Dec(PromptBufferRow, ExpectedAdvance - (Info.dwCursorPosition.Y - BeforeY));
            end;

            GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);

            // Move to the next row when the cursor is at a soft-wrap boundary
            if (J > 0) and (J < LenS) and (Info.dwCursorPosition.X = Info.dwSize.X - 1) and not CursorAtWrapEnd then
            begin
              CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 2;
              CurCol := 1;
            end
            else
            begin
              CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 1;
              CurCol := Info.dwCursorPosition.X + 1;
            end;

            CursorSaved := True;
            if J < LenS then
            begin
              // Write remaining chunk and detect scroll from soft-wrap
              GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
              BeforeY := Info.dwCursorPosition.Y;
              BeforeX := Info.dwCursorPosition.X;
              ConWriteUtf8(Copy(S, J + 1, MaxInt));
              GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
              ExpectedAdvance := (BeforeX + Copy(S, J + 1, MaxInt).Utf8CharCount - 1) div Info.dwSize.X;
              if (Info.dwCursorPosition.Y - BeforeY) < ExpectedAdvance then
                Dec(PromptBufferRow, ExpectedAdvance - (Info.dwCursorPosition.Y - BeforeY));
            end;
          end
          else
            ConWriteUtf8(S);
        end;

        // Capture cursor at end of logical line content for the slow path
        if (not CursorSaved) and (CursorPos = LineStart - 1 + LenS) then
        begin
          GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
          CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 1;
          CurCol := Info.dwCursorPosition.X + 1;
          CursorSaved := True;
        end;

        if I < Lines.Count - 1 then
        begin
          // Clear unused space with the default console attributes
          SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), DefaultAttr);
          ConClearLineFromCursor;
          SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), NormalAttr);

          GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
          if Info.dwCursorPosition.X > 0 then
          begin
            // Detect scroll from CRLF write at the buffer bottom and adjust
            // the prompt row to keep relative calculations accurate
            BeforeY := Info.dwCursorPosition.Y;
            ConWriteUtf8(#13#10);
            GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
            if Info.dwCursorPosition.Y <= BeforeY then
              Dec(PromptBufferRow);
          end
          else
            ConWriteUtf8(#13);

          LineStart := LineStart + LenS + 2;
        end;
      end;

      if not CursorSaved then
      begin
        GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
        CurRow := Info.dwCursorPosition.Y - PromptBufferRow + 1;
        CurCol := Info.dwCursorPosition.X + 1;
      end;

      GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);

      // Clear unused space with the default console attributes
      SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), DefaultAttr);
      ConClearLineFromCursor;

      if Info.dwCursorPosition.X = 0 then
        NewRows := Info.dwCursorPosition.Y - PromptBufferRow + 1
      else
        NewRows := Info.dwCursorPosition.Y - PromptBufferRow + 2;
      if NewRows < 1 then
        NewRows := 1;

      CurrentRowOffset := NewRows - 1;
      if Info.dwCursorPosition.X > 0 then
        Dec(CurrentRowOffset);

      // Clear trailing rows that were used before but are now empty
      if NewRows < LastRedrawRows then
        for I := NewRows to LastRedrawRows - 1 do
        begin
          // Detect scroll from CRLF write at the buffer bottom and adjust
          // the prompt row to keep relative calculations accurate
          BeforeY := Info.dwCursorPosition.Y;
          ConWriteUtf8(#13#10);
          GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), Info);
          if Info.dwCursorPosition.Y <= BeforeY then
            Dec(PromptBufferRow);
          ConClearLineFromCursor;
          Inc(CurrentRowOffset);
        end;

      // Restore prompt attributes for subsequent input editing
      SetConsoleTextAttribute(GetStdHandle(STD_OUTPUT_HANDLE), NormalAttr);
      LastRedrawRows := NewRows;

    finally
      Lines.Free;
    end;

    // Restore the cursor using relative movement
    ConWriteUtf8(#13);
    if CurRow - 1 > CurrentRowOffset then
      ConWriteUtf8(#27'[' + IntToStr(CurRow - 1 - CurrentRowOffset) + 'B')
    else if CurRow - 1 < CurrentRowOffset then
      ConWriteUtf8(#27'[' + IntToStr(CurrentRowOffset - CurRow + 1) + 'A');

    if CurCol > 1 then
      ConWriteUtf8(#27'[' + IntToStr(CurCol) + 'G');

    LastCursorRowOffset := CurRow - 1;

    ShowConsoleCursor;
    SetCursorStyle(FCursorStyle);
  end;

  {$IFDEF WINDOWS}
  procedure ForceConsoleRedraw;
  var
    ConsoleWindow: HWND;
  begin
    ConsoleWindow := GetConsoleWindow;
    if ConsoleWindow <> 0 then
      RedrawWindow(ConsoleWindow, nil, 0,
        RDW_INVALIDATE or RDW_ERASE or RDW_UPDATENOW);
  end;
  {$ENDIF}
begin
  Result := '';
  FPowerShellPrefixEntered := False;
  PowerShellPrefixTick := 0;
  PowerShellLastInputTick := 0;
  Rec := Default(INPUT_RECORD);
  NextRec := Default(INPUT_RECORD);
  PendingHighSurrogate := #0;
  Line := '';
  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
    Line := FAgent.ActiveChat.PromptDraft;

  // Insert the latest agent suggestion into the editable input
  if FHasPendingSuggestedInput then
  begin
    Line := FPendingSuggestedInput;
    FPendingSuggestedInput := string.Empty;
    FHasPendingSuggestedInput := False;

    // Normalize line endings to Windows CRLF
    Line := StringReplace(Line, #13#10, #10, [rfReplaceAll]);
    Line := StringReplace(Line, #13, #10, [rfReplaceAll]);
    Line := StringReplace(Line, #10, #13#10, [rfReplaceAll]);
  end;

  SetCodePage(Line, CP_UTF8, False);
  CursorPos := Length(Line);
  HistIndex := FHistory.Count;
  SelAnchor := -1;
  HasSelection := False;
  SelStart := 0;
  SelEnd := 0;

  PromptText := GetPromptText;
  // Ensure prompt starts on a fresh line after streaming output
  if not FLastCharWasNewLine then
    ConWriteUtf8(LineEnding);

  CapturePromptPosition;

  MessageNavIndex := 0;
  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
    MessageNavIndex := Length(FAgent.ActiveChat.OutputMarks);

  Handle := GetStdHandle(STD_INPUT_HANDLE);
  // Drop input events accumulated while the agent was streaming, a paste
  // sent to a busy console would otherwise flood Line on the next read
  if (Handle <> 0) and (Handle <> INVALID_HANDLE_VALUE) then
  try
    FlushConsoleInputBuffer(Handle);
  except
    ; // Console may be detached
  end;

  // Reset the resume key because its input event was discarded
  FScrollResumeKey := 0;

  // Preserve the default console attributes for clearing unused line space
  ScreenInfo := Default(TConsoleScreenBufferInfo);
  DefaultAttr := 0;
  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
    DefaultAttr := ScreenInfo.wAttributes;

  SetColor(tcPromptInput);
  ConWriteUtf8(PromptText);
  FLastCharWasNewLine := False;
  PromptRow := ConWhereY;
  PromptCol := 0;
  ScreenInfo := Default(TConsoleScreenBufferInfo);
  if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
    PromptCol := ScreenInfo.dwCursorPosition.X;
  LastRedrawRows := 1;
  LastCursorRowOffset := 0;
  NeedRedraw := False;
  PreferredVisualCol := 0;
  PreferredVisualColValid := False;
  CursorAtWrapEnd := False;
  ExitWarningRow := -1;

  // Restore the saved prompt draft on the initial display
  if Line <> string.Empty then
    Redraw;

  while FRunning do
  begin
    // Redraw only when the pending input queue has been processed
    if NeedRedraw then
    begin
      PendingEvents := 0;
      if not GetNumberOfConsoleInputEvents(Handle, PendingEvents) or (PendingEvents = 0) then
      begin
        NeedRedraw := False;
        try
          Redraw;
        except
          ; // Console may be detached mid-redraw, keep the input loop alive
        end;
      end;
    end;

    // Wait for input only until the exit warning expires
    if FExitEscPending then
    begin
      Elapsed := GetTickCount64 - FExitEscTick;

      if Elapsed >= QWord(FEscDelay) then
      begin
        FExitEscPending := False;
        ClearExitWarning;
        NeedRedraw := True;
        Continue;
      end
      else
      begin
        WaitTimeout := DWORD(QWord(FEscDelay) - Elapsed);
        WaitResult := WaitForSingleObject(Handle, WaitTimeout);

        if WaitResult = WAIT_TIMEOUT then
        begin
          FExitEscPending := False;
          ClearExitWarning;
          NeedRedraw := True;
          Continue;
        end;
      end;
    end;

    if not ReadConsoleInputW(Handle, Rec, 1, N) then
      Break;
    if Rec.EventType <> KEY_EVENT then
      Continue;
    if not Rec.Event.KeyEvent.bKeyDown then
      Continue;

    // Ignore the key already handled during output scrolling
    if (FScrollResumeKey <> 0) and (Rec.Event.KeyEvent.wVirtualKeyCode = FScrollResumeKey) then
    begin
      FScrollResumeKey := 0;
      Continue;
    end;

    C := Rec.Event.KeyEvent.unicodechar;
    TypedInput := string.Empty;

    // Handle UTF-16 surrogate pairs
    if (Ord(C) >= $D800) and (Ord(C) <= $DBFF) then
    begin
      PendingHighSurrogate := C;
      Continue;
    end
    else if (Ord(C) >= $DC00) and (Ord(C) <= $DFFF) then
    begin
      if PendingHighSurrogate <> #0 then
      begin
        Wide := PendingHighSurrogate + C;
        TypedInput := UTF8Encode(Wide);
        PendingHighSurrogate := #0;
      end
      else
        Continue;
    end
    else
    begin
      PendingHighSurrogate := #0;

      if Ord(C) >= 32 then
        TypedInput := WideCharToUtf8(C);
    end;

    ShiftPressed := (Rec.Event.KeyEvent.dwControlKeyState and SHIFT_PRESSED) <> 0;
    CtrlPressed := (Rec.Event.KeyEvent.dwControlKeyState and (LEFT_CTRL_PRESSED or RIGHT_CTRL_PRESSED)) <> 0;
    AltPressed := (Rec.Event.KeyEvent.dwControlKeyState and (LEFT_ALT_PRESSED or RIGHT_ALT_PRESSED)) <> 0;

    // Reset exit confirmation when another key is pressed
    if (Rec.Event.KeyEvent.wVirtualKeyCode <> VK_ESCAPE) and FExitEscPending then
    begin
      FExitEscPending := False;
      ClearExitWarning;
    end;

    // Ignore standalone modifier keys to preserve the current viewport
    if Rec.Event.KeyEvent.wVirtualKeyCode in [VK_SHIFT, VK_CONTROL, VK_MENU] then
      Continue;

    if FAskUserInput then
    begin
      // Allow standard text editing and AltGr input
      if (AltPressed and not (CtrlPressed and (TypedInput <> string.Empty))) or (CtrlPressed and not
        AltPressed and not (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_A, VK_V, VK_X])) then
        Continue;

      // Disable history and output navigation while answering
      if Rec.Event.KeyEvent.wVirtualKeyCode in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT] then
        Continue;
    end;

    // Cycle through agent modes with Ctrl+Space
    if CtrlPressed and (Rec.Event.KeyEvent.wVirtualKeyCode = VK_SPACE) then
    begin
      if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      begin
        FAgent.Mode := NextAgentMode(FAgent.Mode);
        PromptText := GetPromptText;
        UpdateConsoleTitle;
        SetColor(tcPromptInput);
        Redraw;
      end;
      Continue;
    end;

    // Toggle archive status of the current chat with Alt+A
    if AltPressed and not CtrlPressed and not ShiftPressed and (Rec.Event.KeyEvent.wVirtualKeyCode = VK_A) then
    begin
      if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      begin
        FAgent.ActiveChat.Archive := not FAgent.ActiveChat.Archive;
        FAgent.SaveProjectData;

        PromptText := GetPromptText;
        SetColor(tcPromptInput);
        Redraw;
      end;
      Continue;
    end;

    // Clear the current chat with Alt+Delete
    if AltPressed and not CtrlPressed and (Rec.Event.KeyEvent.wVirtualKeyCode = VK_DELETE) then
    begin
      HandleBuiltin('cls');
      ResetInput;
      Continue;
    end;

    // Delete the active chat with Ctrl+Shift+Delete
    if CtrlPressed and ShiftPressed and (Rec.Event.KeyEvent.wVirtualKeyCode = VK_DELETE) then
    begin
      if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      begin
        if ConfirmDeleteChat(FAgent.ActiveChat.Name) then
        begin
          if FAgent.DeleteActiveChat then
          begin
            RestoreActiveChat;
            ShowWelcomeBanner;
            UpdateConsoleTitle;
          end;
        end;

        ResetInput;
        Continue;
      end;
    end;

    // Switch projects with Alt+Left/Right or NumPad +/-
    if ((AltPressed and not CtrlPressed and not ShiftPressed) and (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_LEFT, VK_RIGHT])) or
      (not AltPressed and not CtrlPressed and not ShiftPressed and (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_ADD, VK_SUBTRACT])) then
    begin
      // Preserve the current input before switching projects
      SavePromptDraft;

      if Rec.Event.KeyEvent.wVirtualKeyCode in [VK_LEFT, VK_SUBTRACT] then
        HasMore := SwitchActiveProject(-1)
      else
        HasMore := SwitchActiveProject(1);

      if HasMore then
      begin
        Line := string.Empty;
        if Assigned(FAgent.ActiveChat) then
          Line := FAgent.ActiveChat.PromptDraft;
        SetCodePage(Line, CP_UTF8, False);
        CursorPos := Length(Line);
        HistIndex := FHistory.Count;
        ClearSelection;

        PromptText := GetPromptText;
        SetColor(tcPromptInput);
        FLastCharWasNewLine := False;
        PromptRow := ConWhereY;
        ScreenInfo := Default(TConsoleScreenBufferInfo);
        PromptCol := 0;
        if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
          PromptCol := ScreenInfo.dwCursorPosition.X;
        LastRedrawRows := 1;
        Redraw;
      end;
      Continue;
    end;

    // Move the active chat with Ctrl+Shift+Left and Ctrl+Shift+Right
    if CtrlPressed and ShiftPressed and (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_LEFT, VK_RIGHT]) then
    begin
      // Preserve the current input before switching chats
      SavePromptDraft;

      if Rec.Event.KeyEvent.wVirtualKeyCode = VK_LEFT then
        HasMore := MoveActiveChat(-1)
      else
        HasMore := MoveActiveChat(1);

      if HasMore then
      begin
        Line := string.Empty;
        if Assigned(FAgent.ActiveChat) then
          Line := FAgent.ActiveChat.PromptDraft;
        SetCodePage(Line, CP_UTF8, False);
        CursorPos := Length(Line);
        HistIndex := FHistory.Count;
        ClearSelection;

        PromptText := GetPromptText;
        SetColor(tcPromptInput);
        Redraw;
        FLastCharWasNewLine := False;

        ScreenInfo := Default(TConsoleScreenBufferInfo);
        if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
          PromptCol := ScreenInfo.dwCursorPosition.X;

        LastRedrawRows := 1;
      end;
      Continue;
    end;

    // Switch chats with Ctrl+Left and Ctrl+Right
    if CtrlPressed and not ShiftPressed and (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_LEFT, VK_RIGHT]) then
    begin
      // Preserve the current input before changing the active chat
      SavePromptDraft;

      if Rec.Event.KeyEvent.wVirtualKeyCode = VK_LEFT then
        HasMore := SwitchActiveChat(-1)
      else
        HasMore := SwitchActiveChat(1);

      if HasMore then
      begin
        Line := string.Empty;
        if Assigned(FAgent.ActiveChat) then
          Line := FAgent.ActiveChat.PromptDraft;
        SetCodePage(Line, CP_UTF8, False);
        CursorPos := Length(Line);
        HistIndex := FHistory.Count;
        ClearSelection;

        PromptText := GetPromptText;
        SetColor(tcPromptInput);
        FLastCharWasNewLine := False;
        PromptRow := ConWhereY;
        ScreenInfo := Default(TConsoleScreenBufferInfo);
        PromptCol := 0;
        if GetConsoleScreenBufferInfo(GetStdHandle(STD_OUTPUT_HANDLE), ScreenInfo) then
          PromptCol := ScreenInfo.dwCursorPosition.X;
        LastRedrawRows := 1;
        Redraw;
        Continue;
      end;
    end;

    // Reset navigation state when leaving visual cursor navigation
    if not (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_UP, VK_DOWN]) or CtrlPressed then
    begin
      PreferredVisualColValid := False;

      if not (Rec.Event.KeyEvent.wVirtualKeyCode in [VK_HOME, VK_END]) then
        CursorAtWrapEnd := False;
    end;

    case Rec.Event.KeyEvent.wVirtualKeyCode of
      VK_RETURN:
      begin
        IsModifier := ShiftPressed or CtrlPressed;
        HasMore := False;
        if not IsModifier then
        begin
          while PeekConsoleInputW(Handle, NextRec, 1, N) and (N > 0) do
          begin
            if (NextRec.EventType = KEY_EVENT) and NextRec.Event.KeyEvent.bKeyDown then
            begin
              HasMore := True;
              Break;
            end;
            if not ReadConsoleInputW(Handle, NextRec, 1, N) then
              Break;
          end;
        end
        else
        begin
          if PeekConsoleInputW(Handle, NextRec, 1, N) and (N > 0) then
            if (NextRec.EventType = KEY_EVENT) and (NextRec.Event.KeyEvent.wVirtualKeyCode = VK_RETURN) and
              (not NextRec.Event.KeyEvent.bKeyDown) then
              ReadConsoleInputW(Handle, NextRec, 1, N);
        end;
        if IsModifier or HasMore then
        begin
          // Replace selection and insert the line ending at the cursor
          if HasSelection then
          begin
            Delete(Line, SelStart + 1, SelEnd - SelStart);
            CursorPos := SelStart;
            ClearSelection;
          end;

          Insert(LineEnding, Line, CursorPos + 1);
          Inc(CursorPos, Length(LineEnding));
        end
        else
        begin
          // Detect a fast clipboard paste that starts with #
          if FPowerShellPrefixEntered and (Line.Utf8CharCount >= 8) and (PowerShellLastInputTick -
            PowerShellPrefixTick <= 1000) and (UTF8Encode(ReadClipboardText) = Line) then
            FPowerShellPrefixEntered := False;

          // Move to the end of the input and advance using terminal line feed
          CursorPos := Length(Line);
          CursorAtWrapEnd := False;
          ClearSelection;
          Redraw;
          ConWriteUtf8(#13#10);
          ForceConsoleRedraw;
          FLastCharWasNewLine := True;
          Break;
        end;
      end;
      VK_BACK:
      begin
        // Remove the previous input and its result with Ctrl+Backspace or Alt+Backspace
        if (CtrlPressed or AltPressed) and RemoveLastInput then
        begin
          if not FLastInputScreenCleared then
            RestoreActiveChat
          else
            ScrollOutput(2);

          ResetInput;
          Continue;
        end;

        if HasSelection then
        begin
          if SelStart = 0 then
            FPowerShellPrefixEntered := False;

          Delete(Line, SelStart + 1, SelEnd - SelStart);
          CursorPos := SelStart;
          ClearSelection;
        end
        else if CursorPos > 0 then
        begin
          if (CursorPos = 1) and (Line[1] = '#') then
            FPowerShellPrefixEntered := False;

          if (CursorPos >= 2) and (Line[CursorPos] = #10) and (Line[CursorPos - 1] = #13) then
          begin
            Dec(CursorPos, 2);
            Delete(Line, CursorPos + 1, 2);
          end
          else
          begin
            CursorPos := Line.Utf8PrevPos(CursorPos);
            Delete(Line, CursorPos + 1, Line.Utf8NextPos(CursorPos + 1) - CursorPos - 1);
          end;
        end;
      end;
      VK_DELETE:
      begin
        if HasSelection then
        begin
          if SelStart = 0 then
            FPowerShellPrefixEntered := False;

          Delete(Line, SelStart + 1, SelEnd - SelStart);
          CursorPos := SelStart;
          ClearSelection;
        end
        else if (CursorPos = 0) and (Line <> string.Empty) and (Line[1] = '#') then
        begin
          FPowerShellPrefixEntered := False;
          Delete(Line, CursorPos + 1, Line.Utf8NextPos(CursorPos + 1) - CursorPos - 1);
        end
        else if CtrlPressed and (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line = FHistory[HistIndex]) then
        begin
          FHistory.Delete(HistIndex);

          // Synchronize the active chat terminal history
          if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
          begin
            FAgent.ActiveChat.TerminalHistory.Assign(FHistory);
            FAgent.ActiveChat.MarkSessionActive;
          end;

          if HistIndex > 0 then
            Dec(HistIndex);
          if FHistory.Count = 0 then
          begin
            Line := '';
            CursorPos := 0;
            HistIndex := 0;
          end
          else
          begin
            if HistIndex >= FHistory.Count then
              HistIndex := FHistory.Count - 1;
            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);
            CursorPos := Length(Line);
          end;
        end
        else if CursorPos < Length(Line) then
        begin
          if (Line[CursorPos + 1] = #13) and (CursorPos + 1 < Length(Line)) and (Line[CursorPos + 2] = #10) then
            Delete(Line, CursorPos + 1, 2)
          else
            Delete(Line, CursorPos + 1, Line.Utf8NextPos(CursorPos + 1) - CursorPos - 1);
        end;
      end;
      VK_LEFT:
      begin
        if ShiftPressed and not HasSelection then
          SelAnchor := CursorPos
        else if not ShiftPressed then
          ClearSelection;
        if CursorPos > 0 then
        begin
          if (CursorPos >= 2) and (Line[CursorPos] = #10) and (Line[CursorPos - 1] = #13) then
            Dec(CursorPos, 2)
          else
            CursorPos := Line.Utf8PrevPos(CursorPos);
        end;
        if ShiftPressed then
          UpdateSelection;
      end;
      VK_RIGHT:
      begin
        if ShiftPressed and not HasSelection then
          SelAnchor := CursorPos
        else if not ShiftPressed then
          ClearSelection;
        // Utf8NextPos returns 1-based next char start, subtract 1 for byte count
        if CursorPos < Length(Line) then
        begin
          if (CursorPos + 2 <= Length(Line)) and (Line[CursorPos + 1] = #13) and (Line[CursorPos + 2] = #10) then
            Inc(CursorPos, 2)
          else
            CursorPos := Line.Utf8NextPos(CursorPos + 1) - 1;
        end;
        if ShiftPressed then
          UpdateSelection;
      end;
      VK_PRIOR:
      begin
        if AltPressed and not CtrlPressed then
          NavigateMessage(-1)
        else if ShiftPressed and not CtrlPressed then
          ScrollOutput(-3)
        else
          ScrollOutput(-1);
        Continue;
      end;
      VK_NEXT:
      begin
        if AltPressed and not CtrlPressed then
          NavigateMessage(1)
        else if ShiftPressed and not CtrlPressed then
          ScrollOutput(3)
        else
          ScrollOutput(1);
        Continue;
      end;
      VK_HOME:
      begin
        if CtrlPressed then
          PositionInputCursor(False)
        else if Line = string.Empty then
        begin
          ScrollOutput(-2);
          Continue;
        end
        else
        begin
          if ShiftPressed and not HasSelection then
            SelAnchor := CursorPos
          else if not ShiftPressed then
            ClearSelection;
          // Jump to start of the current visual line
          CursorPos := FindVisualLineBoundary(CursorPos, False);
          if ShiftPressed then
            UpdateSelection;
        end;
      end;
      VK_END:
      begin
        if CtrlPressed then
          PositionInputCursor(True)
        else if Line = string.Empty then
        begin
          ScrollOutput(2);
          Continue;
        end
        else
        begin
          if ShiftPressed and not HasSelection then
            SelAnchor := CursorPos
          else if not ShiftPressed then
            ClearSelection;
          // Jump to end of the current visual line
          CursorPos := FindVisualLineBoundary(CursorPos, True);
          if ShiftPressed then
            UpdateSelection;
        end;
      end;
      VK_UP:
        if CtrlPressed and ShiftPressed then
        begin
          if FHistory.Count > 0 then
          begin
            WasAtStart := (Line <> string.Empty) and (CursorPos = 0);

            // Preserve edited history entry before jumping to the beginning
            if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
              AddToHistory(Line);

            HistIndex := 0;
            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);

            if WasAtStart then
              PositionInputCursor(False)
            else
              CursorPos := Length(Line);
          end;
        end
        else if CtrlPressed then
        begin
          WasAtStart := (Line <> string.Empty) and (CursorPos = 0);

          if HistIndex = FHistory.Count then
          begin
            if Line <> string.Empty then
              AddToHistory(Line);
            HistIndex := FHistory.Count - 1;
          end
          else if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
          begin
            // Add edited entry as the newest history item
            AddToHistory(Line);
            HistIndex := FHistory.Count - 1;
            if HistIndex > 0 then
              Dec(HistIndex);
          end
          else if HistIndex > 0 then
            Dec(HistIndex);

          if (HistIndex >= 0) and (HistIndex < FHistory.Count) then
          begin
            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);

            if WasAtStart then
              PositionInputCursor(False)
            else
              CursorPos := Length(Line);
          end;
        end
        else
        begin
          // Preserve selection anchor while extending selection
          if ShiftPressed then
          begin
            if not HasSelection then
              SelAnchor := CursorPos;
          end
          else
            ClearSelection;

          // Move within visual lines first, fall back to history at top
          HasMore := MoveCursorVisual(-1);

          if ShiftPressed then
            UpdateSelection;

          if not HasMore and not ShiftPressed then
          begin
            PreferredVisualColValid := False;
            WasAtStart := (Line <> string.Empty) and (CursorPos = 0);

            if HistIndex = FHistory.Count then
            begin
              // Save current live input so it can be recovered via VK_DOWN
              if Line <> string.Empty then
              begin
                AddToHistory(Line);
                HistIndex := FHistory.Count - 2;
              end
              else
                HistIndex := FHistory.Count - 1;

              if HistIndex < 0 then
                HistIndex := 0;
            end
            else if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
            begin
              // Add edited entry as the newest history item
              AddToHistory(Line);
              HistIndex := FHistory.Count - 1;
              if HistIndex > 0 then
                Dec(HistIndex);
            end
            else if HistIndex > 0 then
              Dec(HistIndex);

            if (HistIndex >= 0) and (HistIndex < FHistory.Count) then
            begin
              Line := FHistory[HistIndex];
              SetCodePage(Line, CP_UTF8, False);

              if WasAtStart then
                PositionInputCursor(False)
              else
                CursorPos := Length(Line);
            end;
          end;
        end;
      VK_DOWN:
        if CtrlPressed and ShiftPressed then
        begin
          if FHistory.Count > 0 then
          begin
            // Preserve edited entry and stay on it
            if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
            begin
              AddToHistory(Line);
              HistIndex := FHistory.Count - 1;
            end
            else
              HistIndex := FHistory.Count - 1;

            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);
            PositionInputCursor(True);
          end;
        end
        else if CtrlPressed then
        begin
          // Preserve edited entry and stay on it
          if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
          begin
            AddToHistory(Line);
            HistIndex := FHistory.Count - 1;
            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);
            CursorPos := Length(Line);
          end
          else if HistIndex < FHistory.Count - 1 then
          begin
            Inc(HistIndex);
            Line := FHistory[HistIndex];
            SetCodePage(Line, CP_UTF8, False);
            CursorPos := Length(Line);
          end
          else if HistIndex = FHistory.Count - 1 then
          begin
            HistIndex := FHistory.Count;
            Line := string.Empty;
            CursorPos := 0;
          end;
        end
        else
        begin
          // Preserve selection anchor while extending selection
          if ShiftPressed then
          begin
            if not HasSelection then
              SelAnchor := CursorPos;
          end
          else
            ClearSelection;

          // Move within visual lines first, fall back to history at bottom
          HasMore := MoveCursorVisual(1);

          if ShiftPressed then
            UpdateSelection;

          if not HasMore and not ShiftPressed then
          begin
            PreferredVisualColValid := False;

            // Preserve edited entry and stay on it
            if (HistIndex >= 0) and (HistIndex < FHistory.Count) and (Line <> FHistory[HistIndex]) then
            begin
              AddToHistory(Line);
              HistIndex := FHistory.Count - 1;
              Line := FHistory[HistIndex];
              SetCodePage(Line, CP_UTF8, False);
              PositionInputCursor(True);
            end
            else if HistIndex < FHistory.Count - 1 then
            begin
              Inc(HistIndex);
              Line := FHistory[HistIndex];
              SetCodePage(Line, CP_UTF8, False);
              PositionInputCursor(True);
            end
            else if HistIndex = FHistory.Count - 1 then
            begin
              HistIndex := FHistory.Count;
              Line := string.Empty;
              CursorPos := 0;
            end;
          end;
        end;
      VK_ESCAPE:
      begin
        if FAskUserInput then
        begin
          if FExitEscPending and (GetTickCount64 - FExitEscTick <= QWord(FEscDelay)) then
          begin
            // Cancel the pending user question
            FExitEscPending := False;
            ClearExitWarning;
            FAskUserCancelled := True;
            Result := string.Empty;
            Exit;
          end;

          FExitEscPending := True;
          FExitEscTick := GetTickCount64;

          // Warn that another Esc press is required to cancel
          ShowExitWarning;
          // Skip Redraw so the warning stays visible
          NeedRedraw := False;
          Continue;
        end
        else if Line <> string.Empty then
        begin
          // First Esc clears the input
          Line := string.Empty;
          CursorPos := 0;
          ClearSelection;
          FExitEscPending := False;
        end
        else
        begin
          if FExitEscPending and (GetTickCount64 - FExitEscTick <= QWord(FEscDelay)) then
          begin
            // Stop the input loop and exit the application
            FExitEscPending := False;
            ClearExitWarning;
            FRunning := False;
            Result := string.Empty;
            Exit;
          end;

          FExitEscPending := True;
          FExitEscTick := GetTickCount64;

          // Warn that another Esc press is required to exit
          ShowExitWarning;
          // Skip Redraw so the warning stays visible
          NeedRedraw := False;
          Continue;
        end;
      end;
      VK_N:
        if CtrlPressed then
        begin
          // Preserve the current input before creating a new chat
          SavePromptDraft;

          HandleBuiltin('new');
          ResetInput;
          Continue;
        end
        else if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
      VK_V:
        if CtrlPressed then
          PasteText(ReadClipboardText)
        else if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
      VK_X:
        if CtrlPressed and HasSelection then
        begin
          CopySelectionToClipboard;

          if SelStart = 0 then
            FPowerShellPrefixEntered := False;

          Delete(Line, SelStart + 1, SelEnd - SelStart);
          CursorPos := SelStart;
          ClearSelection;
        end
        else if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
      VK_A:
        if CtrlPressed then
        begin
          if Line = string.Empty then
            CopyChatToClipboard
          else
          begin
            SelAnchor := 0;
            CursorPos := Length(Line);
            UpdateSelection;
          end;
        end
        else if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
      VK_C:
        if CtrlPressed then
        begin
          if HasSelection then
          begin
            CopySelectionToClipboard;
            ClearSelection;
          end
          else
          begin
            ConGotoXY(1, PromptRow);
            ConClearLineFromCursor;
            ConWriteUtf8(PromptText);
            ConWriteUtf8(Line);
            ConWriteUtf8('^C');
            ConWriteUtf8(LineEnding);
            Line := '';
            CursorPos := 0;
            HistIndex := FHistory.Count;
            SavePromptDraft;
            SetColor(tcPromptInput);
            ConWriteUtf8(PromptText);
            FLastCharWasNewLine := False;
            PromptRow := ConWhereY;
            LastRedrawRows := 1;
            Continue;
          end;
        end
        else if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
      else
        if TypedInput <> string.Empty then
          InsertTypedChar(TypedInput);
    end;

    SavePromptDraft;
    NeedRedraw := True;
  end;

  Result := Line;
  if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
    FAgent.ActiveChat.PromptDraft := string.Empty;

  AddToHistory(Result);
  FPendingOutputStart := -1;

  TrackOutputState(string(PromptText) + string(Line) + LineEnding);

  if not IsChatControlCommand(Result) then
  begin
    if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      FPendingOutputStart := Length(FAgent.ActiveChat.TerminalOutput);

    AppendChatOutput(string(PromptText) + string(Line) + LineEnding);
  end;

  SetColor(tcDefault);
end;

{$ELSE}

procedure TCustomTermManager.SetColor(AColor: TTermColor);
begin
  FCurrentColor := AColor;

  // Store color changes for chat history replay
  AppendChatOutput(#2 + Chr(Ord(AColor)));
end;

function TCustomTermManager.CheckAndConsumeCancel: boolean;
begin
  Result := False;
end;

function TCustomTermManager.ReadLine: string;
var
  S, PromptText, SuggestedInput: string;
begin
  Result := string.Empty;
  PromptText := GetPromptText;
  Write(PromptText);

  SuggestedInput := string.Empty;
  if FHasPendingSuggestedInput then
  begin
    SuggestedInput := FPendingSuggestedInput;
    Write(SuggestedInput);
    FPendingSuggestedInput := string.Empty;
    FHasPendingSuggestedInput := False;
  end;

  if not FRunning then
    Exit;

  ReadLn(S);
  Result := SuggestedInput + S;
  AddToHistory(Result);
  FPendingOutputStart := -1;

  TrackOutputState(PromptText + Result + LineEnding);

  if not IsChatControlCommand(Result) then
  begin
    if Assigned(FAgent) and Assigned(FAgent.ActiveChat) then
      FPendingOutputStart := Length(FAgent.ActiveChat.TerminalOutput);

    AppendChatOutput(PromptText + Result + LineEnding);
  end;
end;

{$ENDIF}

{%EndRegion}

end.
