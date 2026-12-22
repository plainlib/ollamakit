//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit OllamaManager;

{$mode objfpc}{$H+}

interface

uses
  Classes,
  SysUtils,
  Forms,
  Controls,
  Graphics,
  Menus,
  Clipbrd,
  Math,
  DateUtils,
  Dialogs,
  ExtCtrls,
  fpjson,
  jsonparser,
  httpsend,
  blcksock,
  Network,
  OllamaConsts,
  OllamaUtils,
  StringHelper,
  DialogUtils;

type
  {%Region -fold Event handlers }

  // Event fired when the model list is refreshed
  TModelsRefreshedEvent = procedure(Sender: TObject; const OldModels, NewModels: TStringList) of object;
  // Event fired on any error, never raises
  TOllamaErrorEvent = procedure(Sender: TObject; Kind: TOllamaErrorKind; const ModelName: string; const ErrorMsg: string) of object;
  // Event fired when pull progress changes
  TPullProgressEvent = procedure(Sender: TObject; const ModelName: string; Percent: integer) of object;
  // Event fired with detailed pull status and layer progress
  TPullProgressDetailEvent = procedure(Sender: TObject; const ModelName, Status: string; Completed, Total: int64;
    Percent: integer) of object;
  // Text callback for streaming chat, set ACancel to True to abort
  TOllamaStreamCallback = procedure(const AContent: string; var ACancel: boolean) of object;
  // Event fired before a background refresh/connection attempt starts
  TConnectingEvent = procedure(Sender: TObject) of object;
  // Event fired after a successful refresh/connection
  TConnectedEvent = procedure(Sender: TObject) of object;
  // Event fired after disconnected
  TDisconnectedEvent = procedure(Sender: TObject) of object;
  // Occurs when a model start or stop operation completes.
  // Success indicates whether the operation completed successfully.
  TModelOperationEvent = procedure(Sender: TObject; const ModelName: string; External: boolean; Success: boolean;
    const ErrorMsg: string) of object;
  // Result of a completed model update
  TOllamaModelUpdateResult = (murUpdated, murUnchanged, murUnknown);
  // Occurs after a successful model update
  TModelUpdatedEvent = procedure(Sender: TObject; const ModelName: string; UpdateResult: TOllamaModelUpdateResult) of object;
  // Occurs when a model test starts
  TModelTestingEvent = procedure(Sender: TObject; const ModelName: string) of object;
  // Fired around a popup menu rebuild; the app may close/reopen the menu
  TOllamaMenuBuildEvent = procedure(Sender: TObject; APopupMenu: TPopupMenu) of object;

  {%EndRegion}

  // Forward declaration
  TCustomOllamaManager = class;

  { Helper that dispatches pull progress from a worker thread to the main thread }
  TPullProgressCall = class
  public
    Manager: TCustomOllamaManager;
    ModelName: string;
    Status: string;
    Completed: int64;
    Total: int64;
    Pct: integer;
    procedure Fire;
  end;

  { Background worker for long-running Ollama operations }
  TOllamaBgThread = class(TThread)
  private
    FManager: TCustomOllamaManager;
    FModelName: string;
    FOp: TOllamaBgOp;
    FGen: integer;
    Cancelled: boolean;
    FErrorKind: TOllamaErrorKind;
    FErrorMsg: string;
    FTagsJson: string;
    FPsJson: string;
    FResultDigest: string;
    procedure DoFinish;
  protected
    procedure Execute; override;
  public
    constructor Create(AManager: TCustomOllamaManager; AOp: TOllamaBgOp; const AModelName: string; AGen: integer = 0);
  end;

  { Helper that parses NDJSON pull stream chunks and updates progress }
  TPullStreamHelper = class
  public
    Manager: TCustomOllamaManager;
    WorkerThread: TOllamaBgThread;
    ModelName: string;
    Buffer: string;
    Done: boolean;
    LastPct: integer;
    LastStatus: string;
    procedure HandleRaw(const AChunk: string; var ACancel: boolean);
  end;

  { Internal helper that parses SSE chunks and forwards content and thinking }
  TOllamaChatStreamHelper = class
  public
    Buffer: string;
    BufferLength: integer;
    BufferCapacity: integer;
    FullFinal: string;
    AccumulatedToolCalls: string;
    LastPromptEvalCount: integer;
    LastEvalCount: integer;
    LastPromptEvalCachedCount: int64;
    LastPromptEvalDuration: int64;
    LastEvalDuration: int64;
    LastTotalDuration: int64;
    LastLoadDuration: int64;
    Done: boolean;
    Cancelled: boolean;
    UserCallback: TOllamaStreamCallback;
    ThinkingCallback: TOllamaStreamCallback;
    function ParseChunk(const ALine: string; var AContent, AThinking, AToolCalls: string; var ADone: boolean): boolean;
    procedure HandleRaw(const AChunk: string; var ACancel: boolean);
  end;

  { TCustomOllamaManager }
  TCustomOllamaManager = class(TComponent)
  private
    FBaseURL: string;
    FAppName: string;
    FSaveConfig: boolean;
    FPopupMenu: TPopupMenu;
    FKeepAlive: integer;
    // num_ctx value sent with requests, 0 means use Ollama default
    FNumCtx: integer;
    // Model thinking mode sent with requests
    FThinkMode: TOllamaThinkMode;
    // Usage statistics reported by the last completed request
    FLastPromptEvalCount: integer;
    FLastEvalCount: integer;
    FLastPromptEvalCachedCount: int64;
    FLastPromptEvalDuration: int64;
    FLastEvalDuration: int64;
    FLastTotalDuration: int64;
    FLastLoadDuration: int64;
    // Diagnostics reported by the last completed request
    FLastRequestStats: string;
    FAutoRefresh: boolean;
    FConnectionTimeout: integer;
    FRequestTimeout: integer;
    FModelTimeout: integer;
    FPullTimeout: integer;
    FMenuSections: TOllamaMenuSections;

    FOnModelsRefreshed: TModelsRefreshedEvent;
    FOnError: TOllamaErrorEvent;
    FOnPullProgress: TPullProgressEvent;
    FOnPullProgressDetail: TPullProgressDetailEvent;
    FOnConnecting: TConnectingEvent;
    FOnConnected: TConnectedEvent;
    FOnDisconnected: TDisconnectedEvent;
    FOnModelStart: TModelOperationEvent;
    FOnModelStop: TModelOperationEvent;
    FOnModelUpdated: TModelUpdatedEvent;
    FOnModelTesting: TModelTestingEvent;
    FOnMenuUpdating: TOllamaMenuBuildEvent;
    FOnMenuUpdated: TOllamaMenuBuildEvent;
    FOnSettingsChanged: TNotifyEvent;

    // Internal state
    FGroups: TStringList; // ModelName=GroupName
    FFavorites: TStringList;
    FModelAliases: TStringList; // ModelName=Alias
    FPullHistory: TStringList;
    FTestResults: TStringList; // ModelName=GenerationRate
    FInstalledModels: TStringList;
    FInstalledDetails: TStringList; // Name=Full JSON object from /api/tags
    FRunningModels: TStringList;
    FRunningDetails: TStringList;   // Name=Full JSON object from /api/ps
    FLoadingModels: TStringList;
    FUpdatingModels: TStringList;
    FUpdatingDigests: TStringList; // Name=Digest before update
    FStartingModels: TStringList;
    FStartingProgress: TStringList; // Name=Percent
    FTestingModels: TStringList;
    FTestingProgress: TStringList;  // Name=Percent
    FPullProgress: TStringList;     // Name=Percent for pull operations
    FStartSubItems: TStringList;    // Name=Object (TMenuItem)
    FTestSubItems: TStringList;     // Name=Object (TMenuItem)
    FLoadingSubItems: TStringList;  // Name=Object (TMenuItem) for pull items
    FActiveThreads: TList;
    FProgressTimer: TTimer;
    FConnecting: boolean;
    FConnected: boolean;
    FModelsInitialized: boolean;
    FActive: boolean;
    FConnectGen: integer;
    FShutdown: boolean;
    FLastPopupTick: QWord;
    FWasConnectedAtPopup: boolean;
    FInfoGridLineColor: TColor;
    FInfoAlternateColor: TColor;
    FSettingsUpdateCount: integer;
    FSettingsLoaded: boolean;

    // Monitor
    FMonitorTimer: TTimer;
    FMonitorModelState: boolean;
    FMonitorInterval: integer;
    FMonitorInitialized: boolean;
    FInternalModelChanges: TStringList;
    FPrevPopupHandler: TNotifyEvent;

    procedure MonitorTimerTick(Sender: TObject);
    procedure SetMonitorModelState(const Value: boolean);
    procedure SetMonitorInterval(const Value: integer);
    procedure ProcessModelStateChanges(const OldModels, NewModels: TStringList);

    // Popup menu handling
    procedure DoPopup(Sender: TObject);
    procedure BuildPopupMenu;
    procedure ClearPopupMenu;
    procedure UpdatePopupMenuState;

    // HTTP helpers, none of these raise exceptions
    function DoRequest(AMethod: TWebMethod; const Endpoint, JsonBody: string; out Kind: TOllamaErrorKind;
      out ErrorMsg: string; ARequestTimeout: integer = 0): string;
    function ApiGet(const Endpoint: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
    function ApiPost(const Endpoint, JsonBody: string; out Kind: TOllamaErrorKind; out ErrorMsg: string;
      ARequestTimeout: integer = 0): string;
    function RawDelete(const Endpoint, JsonBody: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
    function ParseModels(const JsonStr: string; ADetails: TStringList): TStringList;
    function ValidateModelsJson(const JsonStr: string): boolean;
    function IsCloudModel(const ModelName: string): boolean;
    function ParseModelParameters(const ShowJson: string): TStringList;
    function BuildModelInfo(const ModelName: string): TStringList;

    // Returns GetLastUsageTotal for read-only property
    function GetLastUsageTotal: integer;
    // Builds optional "options" JSON fragment for num_ctx
    function BuildOptionsJson: string;
    // Builds optional thinking JSON fragment
    function BuildThinkJson(AThinkMode: TOllamaThinkMode): string;
    // Error reporting helper
    procedure DoError(Kind: TOllamaErrorKind; const ModelName, Msg: string);

    // Connection lifecycle
    procedure BeginConnect(AForce: boolean = False);
    procedure ProcessRefreshData(const TagsJson, PsJson: string; Kind: TOllamaErrorKind; const ErrorMsg: string; AGen: integer);

    // Menu actions
    procedure MenuPullClick(Sender: TObject);
    procedure MenuUpdateClick(Sender: TObject);
    procedure MenuStopAllClick(Sender: TObject);
    procedure MenuServerClick(Sender: TObject);
    procedure MenuStartClick(Sender: TObject);
    procedure MenuStopClick(Sender: TObject);
    procedure MenuCloneClick(Sender: TObject);
    procedure MenuDeleteClick(Sender: TObject);
    procedure MenuMoveToGroupClick(Sender: TObject);
    procedure MenuFavoriteClick(Sender: TObject);
    procedure MenuCopyNameClick(Sender: TObject);
    procedure MenuRenameAliasClick(Sender: TObject);
    procedure MenuInfoClick(Sender: TObject);
    procedure MenuReconnectClick(Sender: TObject);
    procedure MenuConnectClick(Sender: TObject);
    procedure MenuDisconnectClick(Sender: TObject);
    procedure MenuKeepAliveClick(Sender: TObject);
    procedure MenuCancelPullClick(Sender: TObject);
    procedure MenuTestClick(Sender: TObject);

    // Timer
    procedure ProgressTimerTick(Sender: TObject);

    // Setters
    procedure SetBaseURL(const Value: string);
    procedure SetPendingPulls(Value: TStringList);
    procedure SetPopupMenu(Value: TPopupMenu);
    procedure SetActive(const Value: boolean);
    procedure SetMenuSections(const Value: TOllamaMenuSections);
    procedure SetKeepAlive(const Value: integer);
    procedure SetNumCtx(const Value: integer);
    procedure SetAutoRefresh(const Value: boolean);
    procedure SetConnectionTimeout(const Value: integer);
    procedure SetRequestTimeout(const Value: integer);
    procedure SetModelTimeout(const Value: integer);
    procedure SetPullTimeout(const Value: integer);
    procedure SettingsListChanged(Sender: TObject);

    // Notifies listeners when persistent settings change
    procedure DoSettingsChanged;

    // Streaming pull used by background thread, holds the global SSL lock
    function PullModelStream(const AModelName: string; AThread: TOllamaBgThread; out Kind: TOllamaErrorKind;
      out ErrorMsg: string): boolean;
    // Applies pull progress from worker thread, must run on the main thread
    procedure UpdatePullProgress(const AModelName, AStatus: string; ACompleted, ATotal: int64; APct: integer);
    procedure UpdateModel(const ModelName: string);
    function GetModelDigest(const TagsJson, ModelName: string): string;
    procedure RestoreUpdatedModelMenu(const ModelName: string);
    procedure ShowTestResults(const ModelName, Json: string);
    function TestModelInternal(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // Public API
    // RefreshModels is asynchronous: it starts a background connection/refresh
    // and returns immediately; the result arrives via OnConnected or OnError.
    procedure RefreshModels;
    procedure PullModel(const ModelName: string);
    procedure CancelPullModel(const ModelName: string);
    procedure DeleteModel(const ModelName: string);
    procedure StartModel(const ModelName: string);
    procedure StopModel(const ModelName: string);

    // Enable or disable the whole manager and start/stop connection attempts
    procedure Connect;
    procedure Disconnect;

    // Saves component configuration
    function SaveConfiguration: boolean;
    // Loads component settings
    function LoadConfiguration: boolean;
    // Suspends settings notifications while configuration is being loaded or updated
    procedure BeginSettingsUpdate;
    // Resumes settings notifications after configuration loading or updating
    procedure EndSettingsUpdate;
    // Core API calls, return an empty string on failure and report via OnError
    function Generate(const ModelName, Prompt: string): string;
    function Chat(const ModelName, UserMessage: string): string;
    // Runs a performance test and returns the response with generation statistics
    function TestModel(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
    // Streaming chat with optional tools, returns the final JSON chunk or empty on error
    function ChatStream(const ModelName, MessagesJson, ToolsJson: string; AOnChunk: TOllamaStreamCallback;
      out AKind: TOllamaErrorKind; out AErrorMsg: string): string; overload;
    // Streaming chat with separate content and thinking callbacks
    function ChatStream(const ModelName, MessagesJson, ToolsJson: string; AOnContent, AOnThinking: TOllamaStreamCallback;
      out AKind: TOllamaErrorKind; out AErrorMsg: string): string; overload;
    // Streaming chat with an explicit thinking mode
    function ChatStream(const ModelName, MessagesJson, ToolsJson: string; AOnContent, AOnThinking: TOllamaStreamCallback;
      out AKind: TOllamaErrorKind; out AErrorMsg: string; AThinkMode: TOllamaThinkMode): string; overload;
    // Non-streaming chat with tools, emits thinking and content once each
    function ChatWithTools(const ModelName, MessagesJson, ToolsJson: string; AOnContent, AOnThinking: TOllamaStreamCallback;
      out AKind: TOllamaErrorKind; out AErrorMsg: string): string; overload;
    // Non-streaming chat with an explicit thinking mode
    function ChatWithTools(const ModelName, MessagesJson, ToolsJson: string; AOnContent, AOnThinking: TOllamaStreamCallback;
      out AKind: TOllamaErrorKind; out AErrorMsg: string; AThinkMode: TOllamaThinkMode): string; overload;
    // Non-streaming chat with tools, returns tool_calls only
    function ChatWithTools(const ModelName, MessagesJson, ToolsJson: string; out AKind: TOllamaErrorKind;
      out AErrorMsg: string): string; overload;

    // Synchronous model management, all return False on error and report via OnError
    // ShowModel returns raw JSON from /api/show for the given model
    function ShowModel(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
    // GetVersion returns the Ollama server version as plain text
    function GetVersion(out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
    // CopyModel duplicates a model under a new name
    function CopyModel(const Source, Destination: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
    // CloneModel creates a model using the source model and edited parameters
    function CloneModel(const Source, Destination: string; AParameters: TStrings; out Kind: TOllamaErrorKind;
      out ErrorMsg: string): boolean;
    // CreateModel builds a new model from a Modelfile content
    function CreateModel(const ModelName, ModelfileContent: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
    // LoadModelSync loads the model into memory and waits until ready
    function LoadModelSync(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
    // UnloadModelSync unloads the model from memory immediately
    function UnloadModelSync(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;

    // Called by the background thread via Synchronize
    procedure BgFinished(AOp: TOllamaBgOp; const ModelName: string; Kind: TOllamaErrorKind; const ErrorMsg, AResultDigest: string);
    procedure UnregisterThread(AThread: TThread);

    // Resets usage counters to zero
    procedure ResetUsage;
    // Returns context length of a loaded model from last refresh, 0 if unknown
    function GetModelContextLength(const ModelName: string): int64;
    // Returns cached /api/ps JSON for a running model, fetches on cache miss
    function GetRunningModelJson(const AModelName: string): string;
    // Quick TCP-only reachability check, no HTTP, no SSL, no locks
    function CheckServerReachableQuick(ATimeoutMs: integer = 500): boolean;

    property InstalledModels: TStringList read FInstalledModels;
    property RunningModels: TStringList read FRunningModels;
    property Groups: TStringList read FGroups;
    property Favorites: TStringList read FFavorites;
    property ModelAliases: TStringList read FModelAliases;
    property PullHistory: TStringList read FPullHistory;
    property TestResults: TStringList read FTestResults;
    property PendingPulls: TStringList read FLoadingModels write SetPendingPulls;
    property AppName: string read FAppName write FAppName;
    property SaveConfig: boolean read FSaveConfig write FSaveConfig default True;
    property BaseURL: string read FBaseURL write SetBaseURL;
    property PopupMenu: TPopupMenu read FPopupMenu write SetPopupMenu;
    property Active: boolean read FActive write SetActive default True;
    property IsConnected: boolean read FConnected;
    property IsConnecting: boolean read FConnecting;
    property KeepAlive: integer read FKeepAlive write SetKeepAlive default -1;
    property NumCtx: integer read FNumCtx write SetNumCtx default 0;
    property ThinkMode: TOllamaThinkMode read FThinkMode write FThinkMode default otmDefault;
    property LastPromptEvalCount: integer read FLastPromptEvalCount;
    property LastEvalCount: integer read FLastEvalCount;
    property LastPromptEvalCachedCount: int64 read FLastPromptEvalCachedCount;
    property LastPromptEvalDuration: int64 read FLastPromptEvalDuration;
    property LastEvalDuration: int64 read FLastEvalDuration;
    property LastTotalDuration: int64 read FLastTotalDuration;
    property LastLoadDuration: int64 read FLastLoadDuration;
    property LastUsageTotal: integer read GetLastUsageTotal;
    property LastRequestStats: string read FLastRequestStats;
    property AutoRefresh: boolean read FAutoRefresh write SetAutoRefresh default True;
    property ConnectionTimeout: integer read FConnectionTimeout write SetConnectionTimeout default 10000;
    property RequestTimeout: integer read FRequestTimeout write SetRequestTimeout default 600000;
    property ModelTimeout: integer read FModelTimeout write SetModelTimeout default 300000;
    property PullTimeout: integer read FPullTimeout write SetPullTimeout default 0;
    property MenuSections: TOllamaMenuSections read FMenuSections write SetMenuSections default
      [msPull, msKeepAlive, msServer, msModels, msConnect];
    property MonitorModelState: boolean read FMonitorModelState write SetMonitorModelState default False;
    property MonitorInterval: integer read FMonitorInterval write SetMonitorInterval default 2000;
    property InfoGridLineColor: TColor read FInfoGridLineColor write FInfoGridLineColor;
    property InfoAlternateColor: TColor read FInfoAlternateColor write FInfoAlternateColor;

    property OnModelsRefreshed: TModelsRefreshedEvent read FOnModelsRefreshed write FOnModelsRefreshed;
    property OnError: TOllamaErrorEvent read FOnError write FOnError;
    property OnPullProgress: TPullProgressEvent read FOnPullProgress write FOnPullProgress;
    property OnPullProgressDetail: TPullProgressDetailEvent read FOnPullProgressDetail write FOnPullProgressDetail;
    property OnConnecting: TConnectingEvent read FOnConnecting write FOnConnecting;
    property OnConnected: TConnectedEvent read FOnConnected write FOnConnected;
    property OnDisconnected: TDisconnectedEvent read FOnDisconnected write FOnDisconnected;
    property OnModelStart: TModelOperationEvent read FOnModelStart write FOnModelStart;
    property OnModelStop: TModelOperationEvent read FOnModelStop write FOnModelStop;
    property OnModelUpdated: TModelUpdatedEvent read FOnModelUpdated write FOnModelUpdated;
    property OnModelTesting: TModelTestingEvent read FOnModelTesting write FOnModelTesting;
    property OnMenuUpdating: TOllamaMenuBuildEvent read FOnMenuUpdating write FOnMenuUpdating;
    property OnMenuUpdated: TOllamaMenuBuildEvent read FOnMenuUpdated write FOnMenuUpdated;
    property OnSettingsChanged: TNotifyEvent read FOnSettingsChanged write FOnSettingsChanged;
  end;

  { TOllamaManager }
  TOllamaManager = class(TCustomOllamaManager)
  published
    // Application name used to locate the settings directory
    property AppName;
    // Automatically save and load component configuration
    property SaveConfig;
    // Base address of the Ollama server, e.g. http://localhost:11434
    property BaseURL;
    // Popup menu that receives the model management items; may be nil
    property PopupMenu;
    // keep_alive value sent with start requests; -1 means no time limit
    property KeepAlive;
    // num_ctx value sent with requests, 0 means use Ollama default
    property NumCtx;
    // Master switch; when False no connection attempts are made and the menu is empty
    property Active;
    // When True, the model list is refreshed before each menu popup
    property AutoRefresh;
    // Connection timeout in milliseconds, applied while establishing the connection
    property ConnectionTimeout;
    // Maximum time in milliseconds to wait for a model start or stop operation.
    property ModelTimeout;
    // Timeout in milliseconds for regular API requests
    property RequestTimeout;
    // Per-chunk timeout in milliseconds during pull, 0 means use RequestTimeout
    property PullTimeout;
    // Sections of the popup menu shown to the user; clear a flag to hide it
    property MenuSections;
    // Fired for any API or connection error; never raises
    property OnError;
    // Fired when pull progress changes (currently only start and finish)
    property OnPullProgress;
    // Fired before a background connection or refresh attempt begins
    property OnConnecting;
    // Fired after the model list has been successfully refreshed
    property OnConnected;
    // Fired when the manager is disconnected
    property OnDisconnected;
    // Enables periodic monitoring of running model state
    property MonitorModelState;
    // Polling interval in milliseconds
    property MonitorInterval;
    // Model groups stored as ModelName=GroupName
    property Groups;
    // Favorite model names displayed at the top of the model list
    property Favorites;
    // Model aliases stored as ModelName=Alias
    property ModelAliases;
    // Fired after the installed model list has been refreshed
    property OnModelsRefreshed;
    // Occurs when a model start operation completes.
    property OnModelStart;
    // Occurs when a model stop operation completes.
    property OnModelStop;
    // Fired after a successful model update; reports whether the digest changed
    property OnModelUpdated;
    // Fired before the popup menu contents are rebuilt; the app may save
    // the popup point and close the menu to avoid a jump on GTK2.
    property OnMenuUpdating;
    // Fired after the popup menu contents have been rebuilt; the app may
    // reopen the menu at the saved point.
    property OnMenuUpdated;
    // Occurs when a model test starts
    property OnModelTesting;
    // Fired when a persistent setting is changed
    property OnSettingsChanged;
  end;

implementation

uses Settings;

  {%Region -fold TPullProgressCall }

procedure TPullProgressCall.Fire;
begin
  try
    if Assigned(Manager) then
      Manager.UpdatePullProgress(ModelName, Status, Completed, Total, Pct);
  finally
    Free;
  end;
end;

{%EndRegion}

{%Region -fold TOllamaBgThread }

constructor TOllamaBgThread.Create(AManager: TCustomOllamaManager; AOp: TOllamaBgOp; const AModelName: string; AGen: integer = 0);
begin
  inherited Create(True);
  FreeOnTerminate := True;
  FManager := AManager;
  FOp := AOp;
  FModelName := AModelName;
  FGen := AGen;
  Cancelled := False;
  FErrorKind := oekNone;
  FErrorMsg := '';
  FTagsJson := '';
  FPsJson := '';
  FResultDigest := string.Empty;
  if Assigned(FManager) and Assigned(FManager.FActiveThreads) then
    FManager.FActiveThreads.Add(Self);
  Start;
end;

procedure TOllamaBgThread.Execute;
var
  JsonBody, TagsJson, DigestError: string;
  DigestKind: TOllamaErrorKind;
begin
  try
    if Assigned(FManager) then
    begin
      case FOp of
        boPull:
        begin
          // Streaming pull: parse progress from each chunk, no 30 s timeout
          FManager.PullModelStream(FModelName, Self, FErrorKind, FErrorMsg);

          // Fetch the resulting digest only for model updates
          if (FErrorKind = oekNone) and (FManager.FUpdatingModels.IndexOf(FModelName) >= 0) then
          begin
            TagsJson := FManager.ApiGet('/api/tags', DigestKind, DigestError);
            if DigestKind = oekNone then
              FResultDigest := FManager.GetModelDigest(TagsJson, FModelName);
          end;
        end;
        boStart:
        begin
          JsonBody := Format('{"model":"%s","prompt":"","keep_alive":%d,"stream":false}', [FModelName, FManager.KeepAlive]);
          FManager.ApiPost('/api/generate', JsonBody, FErrorKind, FErrorMsg, FManager.FModelTimeout);
        end;
        boStop:
        begin
          JsonBody := Format('{"model":"%s","prompt":"","keep_alive":0,"stream":false}', [FModelName]);
          FManager.ApiPost('/api/generate', JsonBody, FErrorKind, FErrorMsg, FManager.FModelTimeout);
        end;
        boTest:
        begin
          FResultDigest := FManager.TestModelInternal(FModelName, FErrorKind, FErrorMsg);
        end;
        boRefresh:
        begin
          FTagsJson := FManager.ApiGet('/api/tags', FErrorKind, FErrorMsg);
          if FErrorKind = oekNone then
            FPsJson := FManager.ApiGet('/api/ps', FErrorKind, FErrorMsg);
        end;
        else
          ;
      end;
    end;
  finally
    if Assigned(FManager) then
    begin
      try
        Synchronize(@DoFinish);
      except
        ; // Ignore - cannot reach the main thread during shutdown
      end;
    end;
  end;
end;

procedure TOllamaBgThread.DoFinish;
var
  Mgr: TCustomOllamaManager;
begin
  Mgr := FManager;
  if not Assigned(Mgr) then
    Exit;
  Mgr.UnregisterThread(Self);
  if FOp = boRefresh then
    Mgr.ProcessRefreshData(FTagsJson, FPsJson, FErrorKind, FErrorMsg, FGen)
  else
    Mgr.BgFinished(FOp, FModelName, FErrorKind, FErrorMsg, FResultDigest);
end;

{%EndRegion}

{%Region -fold TPullStreamHelper }

procedure TPullStreamHelper.HandleRaw(const AChunk: string; var ACancel: boolean);
var
  P: integer;
  OneLine: string;
  Data: TJSONData;
  Obj: TJSONObject;
  Status: string;
  Completed, Total: int64;
  Pct: integer;
  Call: TPullProgressCall;
begin
  // Abort pull when the manager is shutting down or cancellation is requested
  if (Assigned(Manager) and Manager.FShutdown) or (Assigned(WorkerThread) and WorkerThread.Cancelled) then
  begin
    ACancel := True;
    Exit;
  end;
  Buffer := Buffer + AChunk;
  P := Pos(#10, Buffer);
  while P > 0 do
  begin
    OneLine := Trim(Copy(Buffer, 1, P - 1));
    Buffer := Copy(Buffer, P + 1, MaxInt);
    if OneLine <> '' then
    begin
      Data := nil;
      try
        try
          Data := GetJSON(OneLine);
        except
          Data := nil;
        end;
        if (Data <> nil) and (Data.JSONType = jtObject) then
        begin
          Obj := TJSONObject(Data);
          Status := Obj.Get('status', '');
          if Status = 'success' then
          begin
            Done := True;
            ACancel := True;
          end
          else
          begin
            Completed := Obj.Get('completed', int64(0));
            Total := Obj.Get('total', int64(0));
            Pct := -1;
            if Total > 0 then
              Pct := Round(Completed * 100 / Total);

            // Forward status changes and progress updates to the main thread
            if (Status <> LastStatus) or ((Total > 0) and (Pct <> LastPct)) then
            begin
              LastStatus := Status;
              if Total > 0 then
                LastPct := Pct;

              Call := TPullProgressCall.Create;
              Call.Manager := Manager;
              Call.ModelName := ModelName;
              Call.Status := Status;
              Call.Completed := Completed;
              Call.Total := Total;
              Call.Pct := Pct;
              TThread.Queue(nil, @Call.Fire);
            end;
          end;
        end;
      finally
        Data.Free;
      end;
    end;
    if ACancel then
      Break;
    P := Pos(#10, Buffer);
  end;
end;

{%EndRegion}

{%Region -fold TOllamaChatStreamHelper }

function TOllamaChatStreamHelper.ParseChunk(const ALine: string; var AContent, AThinking, AToolCalls: string;
  var ADone: boolean): boolean;
var
  Data, MsgData, ToolCallsData: TJSONData;
  Obj, Msg: TJSONObject;
begin
  Result := False;
  AContent := '';
  AThinking := '';
  AToolCalls := '';
  ADone := False;
  Data := nil;
  try
    try
      Data := GetJSON(ALine);
      if (Data = nil) or (Data.JSONType <> jtObject) then
        Exit;
      Obj := TJSONObject(Data);
      MsgData := Obj.Find('message');
      if (MsgData <> nil) and (MsgData.JSONType = jtObject) then
      begin
        Msg := TJSONObject(MsgData);
        AContent := Msg.Get('content', '');
        AThinking := Msg.Get('thinking', '');
        ToolCallsData := Msg.Find('tool_calls');
        if (ToolCallsData <> nil) and (ToolCallsData.JSONType = jtArray) and (TJSONArray(ToolCallsData).Count > 0) then
          AToolCalls := ToolCallsData.AsJSON;
      end;
      ADone := Obj.Get('done', False);
      // Usage counters only present in the final chunk
      if ADone then
      begin
        LastPromptEvalCount := Obj.Get('prompt_eval_count', 0);
        LastEvalCount := Obj.Get('eval_count', 0);
        LastPromptEvalCachedCount := Obj.Get('prompt_eval_cached_count', int64(-1));
        LastPromptEvalDuration := Obj.Get('prompt_eval_duration', int64(0));
        LastEvalDuration := Obj.Get('eval_duration', int64(0));
        LastTotalDuration := Obj.Get('total_duration', int64(0));
        LastLoadDuration := Obj.Get('load_duration', int64(0));
      end;
      Result := True;
    except
      Result := False;
    end;
  finally
    Data.Free;
  end;
end;

procedure TOllamaChatStreamHelper.HandleRaw(const AChunk: string; var ACancel: boolean);
var
  P: integer;
  RequiredLength, Remaining, NewCapacity: integer;
  OneLine, ChunkContent, ChunkThinking, ChunkToolCalls: string;
  IsDone: boolean = False;
begin
  // Reserve buffer capacity to avoid reallocating on every received fragment
  if AChunk <> string.Empty then
  begin
    RequiredLength := BufferLength + Length(AChunk);

    if RequiredLength > BufferCapacity then
    begin
      if BufferCapacity = 0 then
        NewCapacity := 4096
      else
        NewCapacity := BufferCapacity * 2;

      if NewCapacity < RequiredLength then
        NewCapacity := RequiredLength;

      SetLength(Buffer, NewCapacity);
      BufferCapacity := NewCapacity;
    end;

    Move(AChunk[1], Buffer[BufferLength + 1], Length(AChunk));
    Inc(BufferLength, Length(AChunk));
  end;

  ChunkContent := string.Empty;
  ChunkThinking := string.Empty;
  ChunkToolCalls := string.Empty;

  while True do
  begin
    P := 1;
    while (P <= BufferLength) and (Buffer[P] <> #10) do
      Inc(P);

    if P > BufferLength then
      Break;

    OneLine := Trim(Copy(Buffer, 1, P - 1));

    // Keep only the unprocessed part of the buffer
    Remaining := BufferLength - P;
    if Remaining > 0 then
      Move(Buffer[P + 1], Buffer[1], Remaining);
    BufferLength := Remaining;

    if OneLine <> string.Empty then
    begin
      if ParseChunk(OneLine, ChunkContent, ChunkThinking, ChunkToolCalls, IsDone) then
      begin
        // Accumulate tool_calls, they arrive before the final done chunk
        if ChunkToolCalls <> string.Empty then
        begin
          if AccumulatedToolCalls = string.Empty then
            AccumulatedToolCalls := ChunkToolCalls
          else
            AccumulatedToolCalls := Copy(AccumulatedToolCalls, 1, Length(AccumulatedToolCalls) - 1) +
              ',' + Copy(ChunkToolCalls, 2, Length(ChunkToolCalls) - 2) + ']';
        end;

        if IsDone then
        begin
          // Synthesize final chunk with any accumulated tool_calls
          if AccumulatedToolCalls <> string.Empty then
            FullFinal := '{"message":{"role":"assistant","content":"","tool_calls":' + AccumulatedToolCalls + '},"done":true}'
          else
            FullFinal := OneLine;
        end;

        // Emit thinking first, then content
        if (ChunkThinking <> string.Empty) and Assigned(ThinkingCallback) then
        begin
          Cancelled := ACancel;
          ThinkingCallback(ChunkThinking, Cancelled);
          ACancel := Cancelled;
        end;

        if (ChunkContent <> string.Empty) and Assigned(UserCallback) then
        begin
          Cancelled := ACancel;
          UserCallback(ChunkContent, Cancelled);
          ACancel := Cancelled;
        end;

        if IsDone then
        begin
          Done := True;
          ACancel := True;
        end;
      end;
    end;

    if ACancel then
      Break;
  end;
end;

{%EndRegion}

{%Region -fold TCustomOllamaManager }

constructor TCustomOllamaManager.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAppName := string.Empty;
  FSettingsLoaded := False;
  FSaveConfig := True;
  FBaseURL := 'http://localhost:11434';
  FKeepAlive := -1;
  FNumCtx := 0;
  FThinkMode := otmDefault;
  FLastPromptEvalCount := 0;
  FLastEvalCount := 0;
  FLastPromptEvalCachedCount := -1;
  FLastPromptEvalDuration := 0;
  FLastEvalDuration := 0;
  FLastTotalDuration := 0;
  FLastLoadDuration := 0;
  FLastRequestStats := string.Empty;
  FAutoRefresh := True;
  FConnectionTimeout := 10000;
  FRequestTimeout := 600000;
  FModelTimeout := 300000;
  FPullTimeout := 0;
  FMenuSections := [msPull, msKeepAlive, msServer, msModels, msConnect];
  FConnecting := False;
  FConnected := False;
  FModelsInitialized := False;
  FActive := True;
  FConnectGen := 0;
  FShutdown := False;
  FLastPopupTick := 0;
  FWasConnectedAtPopup := False;

  FGroups := TStringList.Create;
  FGroups.NameValueSeparator := '=';

  FFavorites := TStringList.Create;
  FFavorites.Sorted := True;
  FFavorites.Duplicates := dupIgnore;

  FModelAliases := TStringList.Create;
  FModelAliases.NameValueSeparator := '=';

  FPullHistory := TStringList.Create;

  FTestResults := TStringList.Create;
  FTestResults.NameValueSeparator := '=';

  FInstalledModels := TStringList.Create;
  FInstalledDetails := TStringList.Create;
  FRunningModels := TStringList.Create;
  FRunningDetails := TStringList.Create;

  FInstalledDetails.NameValueSeparator := '=';
  FLoadingModels := TStringList.Create;
  FUpdatingModels := TStringList.Create;
  FUpdatingDigests := TStringList.Create;
  FStartingModels := TStringList.Create;
  FTestingModels := TStringList.Create;
  FTestingProgress := TStringList.Create;
  FTestingProgress.NameValueSeparator := '=';
  FTestSubItems := TStringList.Create;

  FUpdatingDigests.NameValueSeparator := '=';
  FStartingProgress := TStringList.Create;
  FPullProgress := TStringList.Create;
  FStartSubItems := TStringList.Create;
  FLoadingSubItems := TStringList.Create;
  FActiveThreads := TList.Create;

  FInstalledModels.Sorted := True;
  FInstalledModels.Duplicates := dupIgnore;
  FRunningModels.Sorted := True;
  FRunningModels.Duplicates := dupIgnore;
  FLoadingModels.Sorted := True;
  FLoadingModels.Duplicates := dupIgnore;
  FUpdatingModels.Sorted := True;
  FUpdatingModels.Duplicates := dupIgnore;

  FRunningDetails.NameValueSeparator := '=';
  FStartingProgress.NameValueSeparator := '=';
  FPullProgress.NameValueSeparator := '=';

  FProgressTimer := TTimer.Create(nil);
  FProgressTimer.Interval := 600;
  FProgressTimer.Enabled := False;
  FProgressTimer.OnTimer := @ProgressTimerTick;

  FMonitorModelState := False;
  FMonitorInterval := 2000;
  FMonitorInitialized := False;
  FInternalModelChanges := TStringList.Create;
  FInternalModelChanges.NameValueSeparator := '=';

  FMonitorTimer := TTimer.Create(nil);
  FMonitorTimer.Enabled := False;
  FMonitorTimer.Interval := FMonitorInterval;
  FMonitorTimer.OnTimer := @MonitorTimerTick;

  FGroups.OnChange := @SettingsListChanged;
  FFavorites.OnChange := @SettingsListChanged;
  FModelAliases.OnChange := @SettingsListChanged;
  FPullHistory.OnChange := @SettingsListChanged;
  FTestResults.OnChange := @SettingsListChanged;
  FLoadingModels.OnChange := @SettingsListChanged;
end;

destructor TCustomOllamaManager.Destroy;
var
  I: integer;
begin
  FShutdown := True;

  if Assigned(FProgressTimer) then
  begin
    FProgressTimer.Enabled := False;
    FreeAndNil(FProgressTimer);
  end;

  for I := FActiveThreads.Count - 1 downto 0 do
  begin
    if TThread(FActiveThreads[I]) is TOllamaBgThread then
      TOllamaBgThread(FActiveThreads[I]).Cancelled := True;
    TThread(FActiveThreads[I]).Terminate;
  end;

  while FActiveThreads.Count > 0 do
    CheckSynchronize(100);

  if FSettingsLoaded then
    SaveConfiguration;

  FActiveThreads.Free;
  FreeAndNil(FGroups);
  FreeAndNil(FFavorites);
  FreeAndNil(FModelAliases);
  FreeAndNil(FPullHistory);
  FreeAndNil(FTestResults);
  FreeAndNil(FInstalledModels);
  FreeAndNil(FInstalledDetails);
  FreeAndNil(FRunningModels);
  FreeAndNil(FRunningDetails);
  FreeAndNil(FLoadingModels);
  FreeAndNil(FUpdatingModels);
  FreeAndNil(FUpdatingDigests);
  FreeAndNil(FStartingModels);
  FreeAndNil(FTestingModels);
  FreeAndNil(FTestingProgress);
  FreeAndNil(FTestSubItems);
  FreeAndNil(FStartingProgress);
  FreeAndNil(FPullProgress);
  FreeAndNil(FStartSubItems);
  FreeAndNil(FLoadingSubItems);
  FreeAndNil(FMonitorTimer);
  FreeAndNil(FInternalModelChanges);
  inherited Destroy;
end;

function TCustomOllamaManager.GetLastUsageTotal: integer;
begin
  Result := FLastPromptEvalCount + FLastEvalCount;
end;

function TCustomOllamaManager.BuildOptionsJson: string;
begin
  if FNumCtx > 0 then
    Result := Format(',"options":{"num_ctx":%d}', [FNumCtx])
  else
    Result := string.Empty;
end;

function TCustomOllamaManager.BuildThinkJson(AThinkMode: TOllamaThinkMode): string;
begin
  case AThinkMode of
    otmOn:
      Result := ',"think":true';
    otmOff:
      Result := ',"think":false';
    otmLow:
      Result := ',"think":"low"';
    otmMedium:
      Result := ',"think":"medium"';
    otmHigh:
      Result := ',"think":"high"';
    else
      Result := string.Empty;
  end;
end;

procedure TCustomOllamaManager.ResetUsage;
begin
  FLastPromptEvalCount := 0;
  FLastEvalCount := 0;
  FLastPromptEvalCachedCount := -1;
  FLastPromptEvalDuration := 0;
  FLastEvalDuration := 0;
  FLastTotalDuration := 0;
  FLastLoadDuration := 0;
  FLastRequestStats := string.Empty;
end;

function TCustomOllamaManager.PullModelStream(const AModelName: string; AThread: TOllamaBgThread;
  out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  JsonBody, Url, ErrFromNetwork: string;
  Tm: TTimeout;
  Helper: TPullStreamHelper;
begin
  Result := False;
  Kind := oekNone;
  ErrorMsg := '';
  if FShutdown or AThread.Cancelled then
  begin
    Kind := oekCancelled;
    ErrorMsg := 'Cancelled';
    Exit;
  end;
  JsonBody := Format('{"name":"%s","stream":true}', [AModelName.EscapeText]);
  // Pull can take a long time, but each individual recv is bounded by the
  // per-chunk timeout. PullTimeout overrides the request timeout when set.
  if FPullTimeout > 0 then
    Tm.Request := FPullTimeout
  else
    Tm.Request := FRequestTimeout;
  Tm.Connection := FConnectionTimeout;
  Url := FBaseURL + '/api/pull';
  Helper := TPullStreamHelper.Create;
  try
    Helper.Manager := Self;
    Helper.WorkerThread := AThread;
    Helper.ModelName := AModelName;
    Helper.Buffer := '';
    Helper.Done := False;
    Helper.LastPct := -1;
    Helper.LastStatus := string.Empty;
    ErrFromNetwork := '';
    // WebStreamRequest holds the global SSL lock, other HTTP calls block until pull ends
    if not TNetwork.WebStreamRequest(wmPost, Url, JsonBody, nil, 'OllamaManager/1.0', 'application/json',
      'application/json', Tm, @Helper.HandleRaw, ErrFromNetwork) then
    begin
      if AThread.Cancelled then
      begin
        Kind := oekCancelled;
        ErrorMsg := 'Cancelled by user';
      end
      else
      begin
        Kind := oekConnection;
        ErrorMsg := ErrFromNetwork;
      end;
      Exit;
    end;

    if AThread.Cancelled then
    begin
      Kind := oekCancelled;
      ErrorMsg := 'Cancelled by user';
      Exit;
    end;

    if Helper.Done then
      Result := True
    else
    begin
      Kind := oekConnection;
      ErrorMsg := 'Pull interrupted before completion';
    end;
  finally
    Helper.Free;
  end;
end;

procedure TCustomOllamaManager.UpdatePullProgress(const AModelName, AStatus: string; ACompleted, ATotal: int64; APct: integer);
var
  Idx: integer;
  SubItem: TMenuItem;
begin
  if FShutdown then
    Exit;

  if APct >= 0 then
  begin
    Idx := FPullProgress.IndexOfName(AModelName);
    if Idx >= 0 then
      FPullProgress.Values[AModelName] := IntToStr(APct)
    else
      FPullProgress.Add(AModelName + '=' + IntToStr(APct));

    // Update the pull progress submenu item
    Idx := FLoadingSubItems.IndexOf(AModelName);
    if Idx >= 0 then
    begin
      SubItem := TMenuItem(FLoadingSubItems.Objects[Idx]);
      if Assigned(SubItem) then
        SubItem.Caption := Format(rsLoadingPercent, [APct]);
    end;

    if Assigned(FOnPullProgress) then
    try
      FOnPullProgress(Self, AModelName, APct);
    except
      ; // Ignore user handler exceptions
    end;
  end;

  if Assigned(FOnPullProgressDetail) then
  try
    FOnPullProgressDetail(Self, AModelName, AStatus, ACompleted, ATotal, APct);
  except
    ; // Ignore user handler exceptions
  end;
end;

procedure TCustomOllamaManager.UpdateModel(const ModelName: string);
var
  Idx: integer;
begin
  if FTestingModels.Count > 0 then
    Exit;
  if FShutdown then
    Exit;

  if (FLoadingModels.IndexOf(ModelName) >= 0) or (FUpdatingModels.IndexOf(ModelName) >= 0) then
    Exit;

  FUpdatingModels.Add(ModelName);

  // Save the current digest to detect whether the model changes
  Idx := FInstalledDetails.IndexOfName(ModelName);
  if Idx >= 0 then
    FUpdatingDigests.Values[ModelName] :=
      GetModelDigest('{"models":[' + FInstalledDetails.ValueFromIndex[Idx] + ']}', ModelName)
  else
    FUpdatingDigests.Values[ModelName] := string.Empty;

  // Clear any stale progress before updating
  Idx := FPullProgress.IndexOfName(ModelName);
  if Idx >= 0 then
    FPullProgress.Delete(Idx);

  if Assigned(FPopupMenu) then
    BuildPopupMenu;

  TOllamaBgThread.Create(Self, boPull, ModelName);
end;

function TCustomOllamaManager.GetModelDigest(const TagsJson, ModelName: string): string;
var
  Data, ModelsData: TJSONData;
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: integer;
  ItemName: string;
begin
  Result := string.Empty;
  Data := nil;
  try
    try
      Data := GetJSON(TagsJson);
      if (Data = nil) or (Data.JSONType <> jtObject) then
        Exit;

      ModelsData := TJSONObject(Data).Find('models');
      if (not Assigned(ModelsData)) or (ModelsData.JSONType <> jtArray) then
        Exit;

      Arr := TJSONArray(ModelsData);
      for I := 0 to Arr.Count - 1 do
      begin
        Obj := Arr.Objects[I];
        ItemName := Obj.Get('name', string.Empty);
        if ItemName = string.Empty then
          ItemName := Obj.Get('model', string.Empty);

        if ItemName = ModelName then
        begin
          Result := Obj.Get('digest', string.Empty);
          Exit;
        end;
      end;
    except
      Result := string.Empty;
    end;
  finally
    Data.Free;
  end;
end;

procedure TCustomOllamaManager.RestoreUpdatedModelMenu(const ModelName: string);
var
  I: integer;
  ModelItem, SubItem: TMenuItem;
  IsRunning, IsStarting, IsFavorite, IsUpdating, IsTesting: boolean;
  IsAnyTesting: boolean;

  function FindModelItem(AParent: TMenuItem): TMenuItem;
  var
    J: integer;
    Child: TMenuItem;
  begin
    Result := nil;

    for J := 0 to AParent.Count - 1 do
    begin
      Child := AParent.Items[J];

      if (Child.Tag = TAG_MODEL) and (Child.Hint = ModelName) then
        Exit(Child);

      Result := FindModelItem(Child);
      if Assigned(Result) then
        Exit;
    end;
  end;

begin
  if not Assigned(FPopupMenu) then
    Exit;

  ModelItem := FindModelItem(FPopupMenu.Items);
  if not Assigned(ModelItem) then
    Exit;

  // Remove stale progress item references
  I := FLoadingSubItems.IndexOf(ModelName);
  if I >= 0 then
    FLoadingSubItems.Delete(I);

  I := FStartSubItems.IndexOf(ModelName);
  if I >= 0 then
    FStartSubItems.Delete(I);

  I := FTestSubItems.IndexOf(ModelName);
  if I >= 0 then
    FTestSubItems.Delete(I);

  IsRunning := FRunningModels.IndexOf(ModelName) >= 0;
  IsStarting := FStartingModels.IndexOf(ModelName) >= 0;
  IsFavorite := FFavorites.IndexOf(ModelName) >= 0;
  IsUpdating := FUpdatingModels.IndexOf(ModelName) >= 0;
  IsTesting := FTestingModels.IndexOf(ModelName) >= 0;
  IsAnyTesting := FTestingModels.Count > 0;

  // Restore the model caption
  if IsFavorite then
    ModelItem.Caption := rsStar + ModelName
  else
    ModelItem.Caption := ModelName;

  if FModelAliases.Values[ModelName] <> string.Empty then
  begin
    if IsFavorite then
      ModelItem.Caption := rsStar + FModelAliases.Values[ModelName]
    else
      ModelItem.Caption := FModelAliases.Values[ModelName];
  end;

  if FTestResults.IndexOfName(ModelName) >= 0 then
    ModelItem.Caption := ModelItem.Caption + ' - ' + FTestResults.Values[ModelName] + ' tok/s';

  ModelItem.Clear;
  ModelItem.Checked := IsRunning or IsStarting;
  ModelItem.Default := ModelItem.Checked;

  if not IsCloudModel(ModelName) then
  begin
    SubItem := TMenuItem.Create(ModelItem);
    if IsStarting then
    begin
      SubItem.Caption := Format(rsStartingPercent, [StrToIntDef(FStartingProgress.Values[ModelName], 0)]);
      FStartSubItems.AddObject(ModelName, SubItem);
    end
    else
      SubItem.Caption := rsStartMenu;

    SubItem.Hint := ModelName;
    SubItem.Enabled := not IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
    SubItem.OnClick := @MenuStartClick;
    ModelItem.Add(SubItem);

    SubItem := TMenuItem.Create(ModelItem);
    SubItem.Caption := rsStopMenu;
    SubItem.Hint := ModelName;
    SubItem.Enabled := IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
    SubItem.OnClick := @MenuStopClick;
    ModelItem.Add(SubItem);

    SubItem := TMenuItem.Create(ModelItem);
    SubItem.Caption := rsCloneMenu;
    SubItem.Hint := ModelName;
    SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
    SubItem.OnClick := @MenuCloneClick;
    ModelItem.Add(SubItem);
  end;

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsDeleteMenu;
  SubItem.Hint := ModelName;
  SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
  SubItem.OnClick := @MenuDeleteClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsUpdateMenu;
  SubItem.Hint := ModelName;
  SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
  SubItem.OnClick := @MenuUpdateClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Hint := ModelName;
  if IsTesting then
  begin
    SubItem.Caption := Format(rsTestingPercent, [StrToIntDef(FTestingProgress.Values[ModelName], 0)]);
    SubItem.Enabled := False;
    FTestSubItems.AddObject(ModelName, SubItem);
  end
  else
  begin
    SubItem.Caption := rsTestMenu;
    SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating;
    SubItem.OnClick := @MenuTestClick;
  end;
  ModelItem.Add(SubItem);

  // Separator before model information
  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := '-';
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsCopyNameMenu;
  SubItem.Hint := ModelName;
  SubItem.OnClick := @MenuCopyNameClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsRenameAliasMenu;
  SubItem.Hint := ModelName;
  SubItem.OnClick := @MenuRenameAliasClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsMoveToGroupMenu;
  SubItem.Hint := ModelName;
  SubItem.OnClick := @MenuMoveToGroupClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  if IsFavorite then
    SubItem.Caption := rsRemoveFromFavoritesMenu
  else
    SubItem.Caption := rsAddToFavoritesMenu;
  SubItem.Hint := ModelName;
  SubItem.OnClick := @MenuFavoriteClick;
  ModelItem.Add(SubItem);

  SubItem := TMenuItem.Create(ModelItem);
  SubItem.Caption := rsInfoMenu;
  SubItem.Hint := ModelName;
  SubItem.OnClick := @MenuInfoClick;
  ModelItem.Add(SubItem);
end;

procedure TCustomOllamaManager.ShowTestResults(const ModelName, Json: string);
var
  Data: TJSONData;
  Values, ResultValues: TStringList;
  TotalDuration, LoadDuration: int64;
  PromptEvalDuration, EvalDuration: int64;
  PromptEvalCount, EvalCount: int64;
  TokensPerSecond: double;
  AliasName, RateText: string;
  RatePos, RateLength, OldRate: integer;
begin
  Data := nil;
  Values := TStringList.Create;
  try
    Values.NameValueSeparator := '=';

    try
      Data := GetJSON(Json);
    except
      Data := nil;
    end;

    if (Data = nil) or (Data.JSONType <> jtObject) then
    begin
      DoError(oekJson, ModelName, 'Invalid benchmark response');
      Exit;
    end;

    TotalDuration := TJSONObject(Data).Get('total_duration', int64(0));
    LoadDuration := TJSONObject(Data).Get('load_duration', int64(0));
    PromptEvalDuration := TJSONObject(Data).Get('prompt_eval_duration', int64(0));
    EvalDuration := TJSONObject(Data).Get('eval_duration', int64(0));
    PromptEvalCount := TJSONObject(Data).Get('prompt_eval_count', int64(0));
    EvalCount := TJSONObject(Data).Get('eval_count', int64(0));

    Values.Add(rsTestLoadDuration + '=' + FormatFloat('0.00', LoadDuration / 1000000000.0) + ' s');

    Values.Add(rsTestPromptTokens + '=' + IntToStr(PromptEvalCount));

    Values.Add(rsTestPromptEvalTime + '=' + FormatFloat('0.00', PromptEvalDuration / 1000000000.0) + ' s');

    if PromptEvalDuration > 0 then
    begin
      TokensPerSecond := PromptEvalCount * 1000000000.0 / PromptEvalDuration;
      Values.Add(rsTestPromptEvalRate + '=' + FormatFloat('0.00', TokensPerSecond) + ' tokens/s');
    end;

    Values.Add(rsTestGeneratedTokens + '=' + IntToStr(EvalCount));

    Values.Add(rsTestGenerationTime + '=' + FormatFloat('0.00', EvalDuration / 1000000000.0) + ' s');

    if EvalDuration > 0 then
    begin
      TokensPerSecond := EvalCount * 1000000000.0 / EvalDuration;

      // Store the rounded generation rate
      RateText := IntToStr(Ceil(TokensPerSecond));
      FTestResults.Values[ModelName] := RateText;

      // Update the benchmark suffix in the model alias
      AliasName := FModelAliases.Values[ModelName];

      if AliasName = string.Empty then
        AliasName := ModelName;

      RateText := ' tok/s';

      if AliasName.EndsWith(RateText) then
      begin
        RateLength := Length(AliasName) - Length(RateText);
        RatePos := RateLength;

        while (RatePos > 0) and (AliasName[RatePos] in ['0'..'9']) do
          Dec(RatePos);

        if (RatePos >= 3) and (RatePos < RateLength) and (Copy(AliasName, RatePos - 2, 3) = ' - ') and
          TryStrToInt(Copy(AliasName, RatePos + 1, RateLength - RatePos), OldRate) then
          Delete(AliasName, RatePos - 2, MaxInt);
      end;

      AliasName := TrimRight(AliasName) + ' - ' + IntToStr(Ceil(TokensPerSecond)) + ' tok/s';
      FModelAliases.Values[ModelName] := AliasName;

      DoSettingsChanged;

      Values.Add(rsTestGenerationRate + '=' + FormatFloat('0.00', TokensPerSecond) + ' tokens/s');
    end;

    Values.Add(rsTestTotalDuration + '=' + FormatFloat('0.00', TotalDuration / 1000000000.0) + ' s');

    ResultValues := TDialogUtils.StringListQueryLite(ModelName + ' - ' + rsTestResultsCaption, Values,
      True, 600, 470, 180, FInfoGridLineColor, FInfoAlternateColor);

    ResultValues.Free;
  finally
    Data.Free;
    Values.Free;
  end;
end;

function TCustomOllamaManager.GetModelContextLength(const ModelName: string): int64;
var
  Idx: integer;
  PsJson: string;
  PsData, ModelsData, Item: TJSONData;
  Arr: TJSONArray;
  Obj: TJSONObject;

  ItemName: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;

// Extracts context_length of one model from /api/ps JSON array
  function ParseFromPs(const AJson: string): int64;
  var
    I: integer;
  begin
    Result := 0;
    ModelsData := nil;
    try
      try
        ModelsData := GetJSON(AJson);
        if (ModelsData = nil) or (ModelsData.JSONType <> jtObject) then
          Exit;
        Arr := TJSONObject(ModelsData).Arrays['models'];
        if not Assigned(Arr) then
          Exit;
        for I := 0 to Arr.Count - 1 do
        begin
          Obj := Arr.Objects[I];
          ItemName := Obj.Get('name', '');
          if ItemName = '' then
            ItemName := Obj.Get('model', '');
          if ItemName = ModelName then
          begin
            Item := Obj.Find('context_length');
            if Item <> nil then
              Result := Item.AsInt64;
            Exit;
          end;
        end;
      except
        Result := 0;
      end;
    finally
      ModelsData.Free;
    end;
  end;

begin
  Result := 0;
  // Fast path: use cached running details from last refresh
  if Assigned(FRunningDetails) then
  begin
    Idx := FRunningDetails.IndexOfName(ModelName);
    if Idx >= 0 then
    begin
      PsJson := FRunningDetails.ValueFromIndex[Idx];
      PsData := nil;
      try
        try
          PsData := GetJSON(PsJson);
          if (PsData <> nil) and (PsData.JSONType = jtObject) then
            Result := TJSONObject(PsData).Get('context_length', int64(0));
        except
          Result := 0;
        end;
      finally
        PsData.Free;
      end;
      if Result > 0 then
        Exit;
    end;
  end;
  // Slow path: query /api/ps synchronously when cache miss
  if FShutdown then
    Exit;
  PsJson := ApiGet('/api/ps', Kind, ErrMsg);
  if Kind <> oekNone then
    Exit;
  Result := ParseFromPs(PsJson);
  // Cache for next callers
  if (Result > 0) and Assigned(FRunningDetails) then
    FRunningDetails.Values[ModelName] := '{"context_length":' + IntToStr(Result) + '}';
end;

function TCustomOllamaManager.GetRunningModelJson(const AModelName: string): string;
var
  Idx: integer;
  PsJson: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  Result := '';
  // Fast path: cached details from the last refresh
  if Assigned(FRunningDetails) then
  begin
    Idx := FRunningDetails.IndexOfName(AModelName);
    if Idx >= 0 then
      Exit(FRunningDetails.ValueFromIndex[Idx]);
  end;
  // Slow path: query /api/ps synchronously and cache the result
  if FShutdown then
    Exit;
  PsJson := ApiGet('/api/ps', Kind, ErrMsg);
  if Kind <> oekNone then
    Exit;
  ParseModels(PsJson, FRunningDetails);
  Idx := FRunningDetails.IndexOfName(AModelName);
  if Idx >= 0 then
    Result := FRunningDetails.ValueFromIndex[Idx];
end;

function TCustomOllamaManager.CheckServerReachableQuick(ATimeoutMs: integer): boolean;
var
  Sock: TTCPBlockSocket;
  U, Scheme, Host: string;
  Port, P: integer;
begin
  Result := False;
  if Trim(FBaseURL) = '' then
    Exit;
  // Parse host and port from BaseURL without any HTTP library
  U := Trim(FBaseURL);
  Scheme := LowerCase(Copy(U, 1, 8));
  if Pos('https://', Scheme) = 1 then
  begin
    U := Copy(U, 9, MaxInt);
    Port := 443;
  end
  else if Pos('http://', Scheme) = 1 then
  begin
    U := Copy(U, 8, MaxInt);
    Port := 80;
  end
  else
    Exit;
  // Cut path, query and fragment
  P := 1;
  while (P <= Length(U)) and not (U[P] in ['/', '?', '#']) do
    Inc(P);
  if P <= Length(U) then
    U := Copy(U, 1, P - 1);
  // Split host:port
  P := Pos(':', U);
  if P > 0 then
  begin
    Host := Copy(U, 1, P - 1);
    Port := StrToIntDef(Copy(U, P + 1, MaxInt), Port);
  end
  else
    Host := U;
  if Host = '' then
    Exit;
  Sock := TTCPBlockSocket.Create;
  try
    Sock.ConnectionTimeout := ATimeoutMs;
    try
      Sock.Connect(Host, IntToStr(Port));
      Result := Sock.LastError = 0;
    except
      Result := False;
    end;
  finally
    Sock.Free;
  end;
end;

procedure TCustomOllamaManager.DoError(Kind: TOllamaErrorKind; const ModelName, Msg: string);
begin
  if Kind = oekNone then
    Exit;
  if not Assigned(FOnError) then
    Exit;
  try
    FOnError(Self, Kind, ModelName, Msg);
  except
    ; // User handler raised an exception; ignore so the manager stays consistent
  end;
end;

procedure TCustomOllamaManager.UnregisterThread(AThread: TThread);
var
  Idx: integer;
begin
  if Assigned(FActiveThreads) then
  begin
    Idx := FActiveThreads.IndexOf(AThread);
    if Idx >= 0 then
      FActiveThreads.Delete(Idx);
  end;
end;

procedure TCustomOllamaManager.BeginConnect(AForce: boolean);
begin
  if FShutdown then
    Exit;
  if csDesigning in ComponentState then
    Exit;
  if not FActive and not AForce then
    Exit;
  if FConnecting then
    Exit;

  // FConnected is not reset here: while a background refresh runs, the
  // existing model list remains visible; the flag changes in ProcessRefreshData.
  Inc(FConnectGen);
  FConnecting := True;

  if Assigned(FOnConnecting) then
  try
    FOnConnecting(Self);
  except
    ; // Ignore user handler exceptions
  end;

  TOllamaBgThread.Create(Self, boRefresh, '', FConnectGen);
end;

procedure TCustomOllamaManager.ProcessModelStateChanges(const OldModels, NewModels: TStringList);
var
  I, Idx: integer;
  ModelName: string;
  HasInternalChanges: boolean;
begin
  HasInternalChanges := False;

  for I := 0 to FInternalModelChanges.Count - 1 do
    if (FInternalModelChanges.ValueFromIndex[I] = 'StartDone') or (FInternalModelChanges.ValueFromIndex[I] = 'StopDone') then
    begin
      HasInternalChanges := True;
      Break;
    end;

  if not FMonitorModelState and not HasInternalChanges then
    Exit;

  // First refresh establishes the baseline without emitting events
  if not FMonitorInitialized then
  begin
    FMonitorInitialized := True;
    Exit;
  end;

  // Detect newly running models
  for I := 0 to NewModels.Count - 1 do
  begin
    ModelName := NewModels[I];
    if OldModels.IndexOf(ModelName) < 0 then
    begin
      // Internal operations already report their own completion event
      Idx := FInternalModelChanges.IndexOfName(ModelName);
      if Idx >= 0 then
      begin
        FInternalModelChanges.Delete(Idx);
        Continue;
      end;

      if Assigned(FOnModelStart) then
      try
        FOnModelStart(Self, ModelName, True, True, string.Empty);
      except
        ; // Ignore user handler exceptions
      end;
    end;
  end;

  // Detect unloaded models
  for I := 0 to OldModels.Count - 1 do
  begin
    ModelName := OldModels[I];
    if NewModels.IndexOf(ModelName) < 0 then
    begin
      // Internal operations already report their own completion event
      Idx := FInternalModelChanges.IndexOfName(ModelName);
      if Idx >= 0 then
      begin
        FInternalModelChanges.Delete(Idx);
        Continue;
      end;

      if Assigned(FOnModelStop) then
      try
        FOnModelStop(Self, ModelName, True, True, string.Empty);
      except
        ; // Ignore user handler exceptions
      end;
    end;
  end;
end;

procedure TCustomOllamaManager.ProcessRefreshData(const TagsJson, PsJson: string; Kind: TOllamaErrorKind;
  const ErrorMsg: string; AGen: integer);
var
  NewInstalled, NewRunning: TStringList;
  OldInstalled, OldRunning: TStringList;
  ModelsChanged: boolean;
  WasConnected: boolean;
  WasConnecting: boolean;
  I: integer;
begin
  if FShutdown then
    Exit;

  // Ignore results from a stale attempt (e.g. after Disconnect or a newer BeginConnect)
  if AGen <> FConnectGen then
    Exit;

  WasConnected := FConnected;
  WasConnecting := FConnecting;
  FConnecting := False;

  if Kind <> oekNone then
  begin
    FConnected := False;
    FMonitorInitialized := False;

    // Retry connection less frequently while the server is unavailable
    if Assigned(FMonitorTimer) and FMonitorModelState and FActive then
      FMonitorTimer.Interval := MONITOR_RETRY_INTERVAL;

    DoError(Kind, '', ErrorMsg);
    if Assigned(FPopupMenu) and (WasConnected or WasConnecting) then
      BuildPopupMenu;
    Exit;
  end;

  // Invalid responses must not be interpreted as an empty model list
  if not ValidateModelsJson(TagsJson) or not ValidateModelsJson(PsJson) then
  begin
    FConnected := False;
    FMonitorInitialized := False;

    if Assigned(FMonitorTimer) and FMonitorModelState and FActive then
      FMonitorTimer.Interval := MONITOR_RETRY_INTERVAL;

    DoError(oekJson, '', 'Invalid model list response from Ollama');
    if Assigned(FPopupMenu) and (WasConnected or WasConnecting) then
      BuildPopupMenu;
    Exit;
  end;

  NewInstalled := nil;
  NewRunning := nil;
  OldInstalled := TStringList.Create;
  OldRunning := TStringList.Create;
  ModelsChanged := False;

  try
    OldInstalled.Assign(FInstalledModels);
    OldRunning.Assign(FRunningModels);

    try
      NewInstalled := ParseModels(TagsJson, FInstalledDetails);
      NewRunning := ParseModels(PsJson, FRunningDetails);

      ModelsChanged := (FInstalledModels.Count <> NewInstalled.Count) or (FRunningModels.Count <> NewRunning.Count);

      if not ModelsChanged then
        for I := 0 to NewInstalled.Count - 1 do
          if FInstalledModels[I] <> NewInstalled[I] then
          begin
            ModelsChanged := True;
            Break;
          end;

      if not ModelsChanged then
        for I := 0 to NewRunning.Count - 1 do
          if FRunningModels[I] <> NewRunning[I] then
          begin
            ModelsChanged := True;
            Break;
          end;

      // Detect running state changes before replacing the old lists
      ProcessModelStateChanges(OldRunning, NewRunning);

      FInstalledModels.Assign(NewInstalled);
      FRunningModels.Assign(NewRunning);
      FConnected := True;

      // Remove completed operation markers that produced no state change
      for I := FInternalModelChanges.Count - 1 downto 0 do
        if (FInternalModelChanges.ValueFromIndex[I] = 'StartDone') or (FInternalModelChanges.ValueFromIndex[I] = 'StopDone') then
          FInternalModelChanges.Delete(I);

      // Restore the normal polling interval after a successful connection
      if Assigned(FMonitorTimer) and FMonitorModelState then
        FMonitorTimer.Interval := FMonitorInterval;

      if Assigned(FOnConnected) then
      try
        FOnConnected(Self);
      except
        ; // Ignore user handler exceptions
      end;

      // Skip the initial model list because it establishes the baseline
      if FModelsInitialized and Assigned(FOnModelsRefreshed) then
      try
        FOnModelsRefreshed(Self, OldInstalled, FInstalledModels);
      except
        ; // Ignore user handler exceptions
      end;

      FModelsInitialized := True;
    except
      // Defensive - should not normally happen
      FConnected := False;
      FMonitorInitialized := False;
    end;
  finally
    NewInstalled.Free;
    NewRunning.Free;
    OldInstalled.Free;
    OldRunning.Free;
  end;

  // Rebuild the popup when possible and synchronize its current state
  if Assigned(FPopupMenu) and ((FConnected <> WasConnected) or ModelsChanged) then
  begin
    BuildPopupMenu;
    UpdatePopupMenuState;
  end;
end;

procedure TCustomOllamaManager.BgFinished(AOp: TOllamaBgOp; const ModelName: string; Kind: TOllamaErrorKind;
  const ErrorMsg, AResultDigest: string);
var
  Idx: integer;
  Success, IsUpdate, IsTest: boolean;
  BeforeDigest: string;
begin
  if FShutdown then
    Exit;

  IsUpdate := (AOp = boPull) and (FUpdatingModels.IndexOf(ModelName) >= 0);
  IsTest := AOp = boTest;
  BeforeDigest := string.Empty;

  if IsUpdate then
  begin
    BeforeDigest := FUpdatingDigests.Values[ModelName];

    Idx := FUpdatingDigests.IndexOfName(ModelName);
    if Idx >= 0 then
      FUpdatingDigests.Delete(Idx);

    Idx := FUpdatingModels.IndexOf(ModelName);
    if Idx >= 0 then
      FUpdatingModels.Delete(Idx);
  end;

  Idx := FLoadingModels.IndexOf(ModelName);
  if Idx >= 0 then
    FLoadingModels.Delete(Idx);

  Idx := FPullProgress.IndexOfName(ModelName);
  if Idx >= 0 then
    FPullProgress.Delete(Idx);

  Idx := FStartingModels.IndexOf(ModelName);
  if Idx >= 0 then
    FStartingModels.Delete(Idx);

  Idx := FStartingProgress.IndexOfName(ModelName);
  if Idx >= 0 then
    FStartingProgress.Delete(Idx);

  // Clear test progress
  if IsTest then
  begin
    Idx := FTestingModels.IndexOf(ModelName);
    if Idx >= 0 then
      FTestingModels.Delete(Idx);

    Idx := FTestingProgress.IndexOfName(ModelName);
    if Idx >= 0 then
      FTestingProgress.Delete(Idx);

    Idx := FTestSubItems.IndexOf(ModelName);
    if Idx >= 0 then
      FTestSubItems.Delete(Idx);
  end;

  Success := Kind = oekNone;

  // Remove the completed start progress item reference
  if AOp = boStart then
  begin
    Idx := FStartSubItems.IndexOf(ModelName);
    if Idx >= 0 then
      FStartSubItems.Delete(Idx);
  end;

  // Keep successful operation markers until the next state refresh
  Idx := FInternalModelChanges.IndexOfName(ModelName);
  if Idx >= 0 then
  begin
    if Success then
    begin
      if AOp = boStart then
        FInternalModelChanges.ValueFromIndex[Idx] := 'StartDone'
      else if AOp = boStop then
        FInternalModelChanges.ValueFromIndex[Idx] := 'StopDone';
    end
    else
      FInternalModelChanges.Delete(Idx);
  end;

  if Kind <> oekNone then
    DoError(Kind, ModelName, ErrorMsg);

  if IsTest then
  begin
    if Success then
      ShowTestResults(ModelName, AResultDigest);

    if Assigned(FPopupMenu) then
    begin
      BuildPopupMenu;
      UpdatePopupMenuState;
    end;
  end;

  case AOp of
    boStart:
      if Assigned(FOnModelStart) then
      try
        FOnModelStart(Self, ModelName, False, Success, ErrorMsg);
      except
        ; // Ignore user handler exceptions
      end;
    boStop:
      if Assigned(FOnModelStop) then
      try
        FOnModelStop(Self, ModelName, False, Success, ErrorMsg);
      except
        ; // Ignore user handler exceptions
      end;
    else
      ;
  end;

  // Update the loading item in place without closing the popup
  if (AOp = boPull) and not IsUpdate and Assigned(FPopupMenu) then
    BuildPopupMenu;

  // Restore the model submenu immediately after the update
  if IsUpdate then
  begin
    RestoreUpdatedModelMenu(ModelName);

    if Success and Assigned(FOnModelUpdated) then
    begin
      if (BeforeDigest <> string.Empty) and (AResultDigest <> string.Empty) then
      begin
        if BeforeDigest <> AResultDigest then
          FOnModelUpdated(Self, ModelName, murUpdated)
        else
          FOnModelUpdated(Self, ModelName, murUnchanged);
      end
      else
        FOnModelUpdated(Self, ModelName, murUnknown);
    end;
  end;

  // Invalidate any refresh started before the model operation completed
  Inc(FConnectGen);
  FConnecting := False;

  if Assigned(FPopupMenu) or FMonitorModelState then
    BeginConnect;

  if (FStartingModels.Count = 0) and (FTestingModels.Count = 0) and Assigned(FProgressTimer) then
    FProgressTimer.Enabled := False;
end;

procedure TCustomOllamaManager.Loaded;
begin
  inherited Loaded;
  // Remove stale items streamed from a previous design-time build; only
  // relevant in the IDE so the .lfm is not polluted on the next save
  if (csDesigning in ComponentState) and Assigned(FPopupMenu) then
  begin
    ClearPopupMenu;
    Exit;
  end;
  // Build the menu after all streamed properties have been initialized
  if Assigned(FPopupMenu) then
    BuildPopupMenu;

  // Initialize model data only when a menu or model monitoring requires it
  if FActive and (Assigned(FPopupMenu) or FMonitorModelState) then
    BeginConnect;
end;

procedure TCustomOllamaManager.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FPopupMenu) then
    SetPopupMenu(nil);
end;

procedure TCustomOllamaManager.SetBaseURL(const Value: string);
var
  NewURL: string;
begin
  NewURL := TrimRight(Value);
  while NewURL.EndsWith('/') do
    NewURL := NewURL.Substring(0, NewURL.Length - 1);
  if NewURL = FBaseURL then
    Exit;
  FBaseURL := NewURL;
  DoSettingsChanged;
  FConnected := False;
  FModelsInitialized := False;
  FMonitorInitialized := False;
  FRunningModels.Clear;
  FRunningDetails.Clear;
  FInternalModelChanges.Clear;

  // Invalidate any in-flight connection to the previous address so that
  // its result is ignored and the next attempt targets the new address
  Inc(FConnectGen);
  FConnecting := False;

  if Assigned(FMonitorTimer) and FMonitorModelState and FActive then
    FMonitorTimer.Interval := MONITOR_RETRY_INTERVAL;

  if (Assigned(FPopupMenu) and FAutoRefresh) or FMonitorModelState then
    BeginConnect;
end;

procedure TCustomOllamaManager.SetPendingPulls(Value: TStringList);
var
  I: integer;
  ModelName: string;
begin
  if not Assigned(Value) then
    Exit;

  // Resume previously pending pull operations
  for I := 0 to Value.Count - 1 do
  begin
    ModelName := Trim(Value[I]);
    if ModelName <> string.Empty then
      PullModel(ModelName);
  end;
end;

procedure TCustomOllamaManager.SetPopupMenu(Value: TPopupMenu);
begin
  if FPopupMenu = Value then
    Exit;

  FStartSubItems.Clear;
  FLoadingSubItems.Clear;

  if Assigned(FPopupMenu) then
  begin
    if Assigned(FPrevPopupHandler) then
      FPopupMenu.OnPopup := FPrevPopupHandler
    else
      FPopupMenu.OnPopup := nil;
    FPopupMenu.RemoveFreeNotification(Self);
  end;

  FPopupMenu := Value;

  if Assigned(FPopupMenu) then
  begin
    FPopupMenu.FreeNotification(Self);
    FPrevPopupHandler := FPopupMenu.OnPopup;
    FPopupMenu.OnPopup := @DoPopup;

    // Build the connection menu even when the manager is inactive
    BuildPopupMenu;

    if FActive then
      BeginConnect;
  end;
end;

procedure TCustomOllamaManager.SetActive(const Value: boolean);
begin
  if FActive = Value then
    Exit;
  FActive := Value;
  DoSettingsChanged;

  if Assigned(FMonitorTimer) then
    FMonitorTimer.Enabled := Value and FMonitorModelState;

  if Value then
  begin
    if Assigned(FPopupMenu) or FMonitorModelState then
      BeginConnect;
  end
  else
  begin
    // Invalidate any pending background result and drop connection state
    Inc(FConnectGen);
    FConnecting := False;
    FConnected := False;
    FMonitorInitialized := False;

    if Assigned(FOnDisconnected) then
    try
      FOnDisconnected(Self);
    except
      ; // Ignore user handler exceptions
    end;

    if Assigned(FPopupMenu) then
      BuildPopupMenu;
  end;
end;

procedure TCustomOllamaManager.SetMenuSections(const Value: TOllamaMenuSections);
begin
  if FMenuSections = Value then
    Exit;
  FMenuSections := Value;
  if Assigned(FPopupMenu) then
    BuildPopupMenu;
end;

procedure TCustomOllamaManager.SetKeepAlive(const Value: integer);
begin
  if FKeepAlive = Value then
    Exit;

  FKeepAlive := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetNumCtx(const Value: integer);
begin
  if FNumCtx = Value then
    Exit;

  FNumCtx := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetAutoRefresh(const Value: boolean);
begin
  if FAutoRefresh = Value then
    Exit;

  FAutoRefresh := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetConnectionTimeout(const Value: integer);
begin
  if FConnectionTimeout = Value then
    Exit;

  FConnectionTimeout := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetRequestTimeout(const Value: integer);
begin
  if FRequestTimeout = Value then
    Exit;

  FRequestTimeout := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetModelTimeout(const Value: integer);
begin
  if FModelTimeout = Value then
    Exit;

  FModelTimeout := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SetPullTimeout(const Value: integer);
begin
  if FPullTimeout = Value then
    Exit;

  FPullTimeout := Value;
  DoSettingsChanged;
end;

procedure TCustomOllamaManager.SettingsListChanged(Sender: TObject);
begin
  DoSettingsChanged;
end;

function TCustomOllamaManager.SaveConfiguration: boolean;
begin
  Result := SaveManagerSettings(Self);
end;

function TCustomOllamaManager.LoadConfiguration: boolean;
begin
  BeginSettingsUpdate;
  try
    Result := LoadManagerSettings(Self);
  finally
    EndSettingsUpdate;
    FSettingsLoaded := True;
  end;
end;

procedure TCustomOllamaManager.BeginSettingsUpdate;
begin
  Inc(FSettingsUpdateCount);
end;

procedure TCustomOllamaManager.EndSettingsUpdate;
begin
  if FSettingsUpdateCount > 0 then
    Dec(FSettingsUpdateCount);
end;

procedure TCustomOllamaManager.DoSettingsChanged;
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

procedure TCustomOllamaManager.Connect;
begin
  SetActive(True);
end;

procedure TCustomOllamaManager.Disconnect;
begin
  SetActive(False);
end;

procedure TCustomOllamaManager.DoPopup(Sender: TObject);
begin
  FLastPopupTick := GetTickCount64;
  FWasConnectedAtPopup := FConnected;
  if FActive and FAutoRefresh and not FConnecting then
    BeginConnect;
  BuildPopupMenu;
end;

procedure TCustomOllamaManager.ClearPopupMenu;
var
  I: integer;
  Item: TMenuItem;
begin
  if not Assigned(FPopupMenu) then
    Exit;

  FStartSubItems.Clear;
  FTestSubItems.Clear;
  FLoadingSubItems.Clear;

  for I := FPopupMenu.Items.Count - 1 downto 0 do
  begin
    Item := FPopupMenu.Items[I];
    if (Item.Tag = TAG_PULL) or (Item.Tag = TAG_SERVER) or (Item.Tag = TAG_MODEL) or (Item.Tag = TAG_LOADING) or
      (Item.Tag = TAG_SEPARATOR) or (Item.Tag = TAG_CONNECTION) or (Item.Tag = TAG_KEEPALIVE) or
      (Item.Tag = TAG_STOP_ALL) or (Item.Tag = TAG_GROUP) then
      FPopupMenu.Items.Delete(I);
  end;
end;

procedure TCustomOllamaManager.UpdatePopupMenuState;
var
  I, Offset: integer;
  ModelName: string;
  IsRunning, IsStarting, IsUpdating, IsTesting, IsAnyTesting: boolean;
  SubItem: TMenuItem;

  procedure UpdateModelItem(AItem: TMenuItem);
  var
    I: integer;
    Child: TMenuItem;
    CaptionText: string;
  begin
    if AItem.Tag = TAG_MODEL then
    begin
      ModelName := AItem.Hint;

      // Synchronize the model caption with the current settings
      CaptionText := ModelName;

      if FModelAliases.Values[ModelName] <> string.Empty then
        CaptionText := FModelAliases.Values[ModelName];

      if FFavorites.IndexOf(ModelName) >= 0 then
        CaptionText := rsStar + CaptionText;

      AItem.Caption := CaptionText;

      IsRunning := FRunningModels.IndexOf(ModelName) >= 0;
      IsStarting := FStartingModels.IndexOf(ModelName) >= 0;
      IsUpdating := FUpdatingModels.IndexOf(ModelName) >= 0;
      IsTesting := FTestingModels.IndexOf(ModelName) >= 0;
      IsAnyTesting := FTestingModels.Count > 0;

      AItem.Checked := IsRunning or IsStarting;
      AItem.Default := AItem.Checked;

      // Cloud models do not have Start, Stop and Clone commands
      if IsCloudModel(ModelName) then
        Offset := -3
      else
        Offset := 0;

      if Offset = 0 then
      begin
        // Start
        if AItem.Count > 0 then
        begin
          SubItem := AItem.Items[0];
          SubItem.Caption := rsStartMenu;
          SubItem.Enabled := not IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
          SubItem.OnClick := @MenuStartClick;
        end;

        // Stop
        if AItem.Count > 1 then
        begin
          SubItem := AItem.Items[1];
          SubItem.Caption := rsStopMenu;
          SubItem.Enabled := IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
          SubItem.OnClick := @MenuStopClick;
        end;

        // Clone
        if AItem.Count > 2 then
        begin
          SubItem := AItem.Items[2];
          SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
        end;
      end;

      // Delete
      if AItem.Count > 3 + Offset then
      begin
        SubItem := AItem.Items[3 + Offset];
        SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
      end;

      // Update
      if AItem.Count > 4 + Offset then
      begin
        SubItem := AItem.Items[4 + Offset];
        SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
      end;

      // Test
      if AItem.Count > 5 + Offset then
      begin
        SubItem := AItem.Items[5 + Offset];
        SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating;

        if not IsTesting then
          SubItem.OnClick := @MenuTestClick
        else
          SubItem.OnClick := nil;
      end;

      Exit;
    end;

    for I := 0 to AItem.Count - 1 do
    begin
      Child := AItem.Items[I];
      UpdateModelItem(Child);
    end;
  end;

begin
  if not Assigned(FPopupMenu) then
    Exit;

  // Update all model submenus without rebuilding the popup
  for I := 0 to FPopupMenu.Items.Count - 1 do
  begin
    SubItem := FPopupMenu.Items[I];

    if SubItem.Tag = TAG_STOP_ALL then
      SubItem.Enabled := (FRunningModels.Count > 0) and (FTestingModels.Count = 0)
    else
      UpdateModelItem(SubItem);
  end;
end;

procedure TCustomOllamaManager.BuildPopupMenu;
var
  I, Pct, InsertPos, ProgIdx, Pass: integer;
  ModelItem, SubItem, GroupItem: TMenuItem;
  ModelName, GroupName: string;
  GroupItems, ModelList: TStringList;
  GroupIndex: integer;
  IsRunning, IsStarting, IsFavorite, IsUpdating, IsTesting, IsAnyTesting: boolean;
  HasContentAbove: boolean;
  HasModels: boolean;
begin
  if not Assigned(FPopupMenu) then
    Exit;
  if csDesigning in ComponentState then
    Exit;

  if Assigned(FOnMenuUpdating) then
  try
    FOnMenuUpdating(Self, FPopupMenu);
  except
    ; // Ignore user handler exceptions
  end;

  // Do not rebuild the menu while it is displayed
  if Assigned(FPopupMenu) and (ActivePopupMenu = FPopupMenu) then
    Exit;

  ClearPopupMenu;

  InsertPos := 0;
  HasContentAbove := False;

  // Content block is shown only while the manager is active
  if FActive then
  begin
    // Pull item is available only after a successful connection
    if FConnected and (msPull in FMenuSections) then
    begin
      ModelItem := TMenuItem.Create(FPopupMenu);
      ModelItem.Caption := rsPullModelMenu;
      ModelItem.Tag := TAG_PULL;
      ModelItem.OnClick := @MenuPullClick;
      FPopupMenu.Items.Insert(InsertPos, ModelItem);
      Inc(InsertPos);
      HasContentAbove := True;
    end;

    // Stop all running local models
    if FConnected then
    begin
      ModelItem := TMenuItem.Create(FPopupMenu);
      ModelItem.Caption := rsStopAllMenu;
      ModelItem.Tag := TAG_STOP_ALL;
      ModelItem.Enabled := (FRunningModels.Count > 0) and (FTestingModels.Count = 0);
      ModelItem.OnClick := @MenuStopAllClick;
      FPopupMenu.Items.Insert(InsertPos, ModelItem);
      Inc(InsertPos);
      HasContentAbove := True;
    end;

    // Keep Alive settings
    if FConnected and (msKeepAlive in FMenuSections) then
    begin
      ModelItem := TMenuItem.Create(FPopupMenu);
      ModelItem.Caption := rsKeepAliveMenu;
      ModelItem.Tag := TAG_KEEPALIVE;
      FPopupMenu.Items.Insert(InsertPos, ModelItem);
      Inc(InsertPos);

      SubItem := TMenuItem.Create(ModelItem);
      SubItem.Caption := rsKeepAliveForever;
      SubItem.Tag := -1;
      SubItem.Checked := FKeepAlive = -1;
      SubItem.OnClick := @MenuKeepAliveClick;
      ModelItem.Add(SubItem);

      SubItem := TMenuItem.Create(ModelItem);
      SubItem.Caption := rsKeepAlive1Hour;
      SubItem.Tag := 3600;
      SubItem.Checked := FKeepAlive = 3600;
      SubItem.OnClick := @MenuKeepAliveClick;
      ModelItem.Add(SubItem);

      SubItem := TMenuItem.Create(ModelItem);
      SubItem.Caption := rsKeepAlive2Hours;
      SubItem.Tag := 7200;
      SubItem.Checked := FKeepAlive = 7200;
      SubItem.OnClick := @MenuKeepAliveClick;
      ModelItem.Add(SubItem);

      SubItem := TMenuItem.Create(ModelItem);
      SubItem.Caption := rsKeepAlive3Hours;
      SubItem.Tag := 10800;
      SubItem.Checked := FKeepAlive = 10800;
      SubItem.OnClick := @MenuKeepAliveClick;
      ModelItem.Add(SubItem);

      HasContentAbove := True;
    end;

    if FConnected then
    begin
      if msModels in FMenuSections then
      begin
        HasModels := (FInstalledModels.Count > 0) or (FLoadingModels.Count > 0);

        // Separator between the Pull item and the model list
        if HasContentAbove and HasModels then
        begin
          ModelItem := TMenuItem.Create(FPopupMenu);
          ModelItem.Caption := '-';
          ModelItem.Tag := TAG_SEPARATOR;
          FPopupMenu.Items.Insert(InsertPos, ModelItem);
          Inc(InsertPos);
        end;

        GroupItems := TStringList.Create;
        ModelList := TStringList.Create;
        try
          GroupItems.Sorted := True;
          GroupItems.Duplicates := dupIgnore;

          // Build the model list with favorites first
          for Pass := 0 to 1 do
            for I := 0 to FInstalledModels.Count - 1 do
            begin
              ModelName := FInstalledModels[I];

              if FLoadingModels.IndexOf(ModelName) >= 0 then
                Continue;

              IsFavorite := FFavorites.IndexOf(ModelName) >= 0;

              if IsFavorite = (Pass = 0) then
                ModelList.Add(ModelName);
            end;

          // Create model menu items
          for I := 0 to ModelList.Count - 1 do
          begin
            ModelName := ModelList[I];

            IsRunning := FRunningModels.IndexOf(ModelName) >= 0;
            IsStarting := FStartingModels.IndexOf(ModelName) >= 0;
            IsFavorite := FFavorites.IndexOf(ModelName) >= 0;
            IsUpdating := FUpdatingModels.IndexOf(ModelName) >= 0;
            IsTesting := FTestingModels.IndexOf(ModelName) >= 0;
            IsAnyTesting := FTestingModels.Count > 0;

            ModelItem := TMenuItem.Create(FPopupMenu);
            if IsFavorite then
              ModelItem.Caption := rsStar + ModelName
            else
              ModelItem.Caption := ModelName;

            // Display the alias while keeping the original model name in Hint
            if FModelAliases.Values[ModelName] <> string.Empty then
            begin
              if IsFavorite then
                ModelItem.Caption := rsStar + FModelAliases.Values[ModelName]
              else
                ModelItem.Caption := FModelAliases.Values[ModelName];
            end;

            ModelItem.Tag := TAG_MODEL;
            ModelItem.Hint := ModelName;

            ModelItem.Checked := IsRunning or IsStarting;
            ModelItem.Default := ModelItem.Checked;

            // Disable operational actions while this model is busy or another test is running
            if not IsCloudModel(ModelName) then
            begin
              SubItem := TMenuItem.Create(ModelItem);
              if IsStarting then
              begin
                Pct := StrToIntDef(FStartingProgress.Values[ModelName], 0);
                SubItem.Caption := Format(rsStartingPercent, [Pct]);
                FStartSubItems.AddObject(ModelName, SubItem);
              end
              else
                SubItem.Caption := rsStartMenu;
              SubItem.Hint := ModelName;
              SubItem.Enabled := not IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
              SubItem.OnClick := @MenuStartClick;
              ModelItem.Add(SubItem);

              SubItem := TMenuItem.Create(ModelItem);
              SubItem.Caption := rsStopMenu;
              SubItem.Hint := ModelName;
              SubItem.Enabled := IsRunning and not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
              SubItem.OnClick := @MenuStopClick;
              ModelItem.Add(SubItem);

              SubItem := TMenuItem.Create(ModelItem);
              SubItem.Caption := rsCloneMenu;
              SubItem.Hint := ModelName;
              SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
              SubItem.OnClick := @MenuCloneClick;
              ModelItem.Add(SubItem);
            end;

            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := rsDeleteMenu;
            SubItem.Hint := ModelName;
            SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
            SubItem.OnClick := @MenuDeleteClick;
            ModelItem.Add(SubItem);

            SubItem := TMenuItem.Create(ModelItem);
            if IsUpdating then
            begin
              Pct := StrToIntDef(FPullProgress.Values[ModelName], 0);
              SubItem.Caption := Format(rsLoadingPercent, [Pct]);
              FLoadingSubItems.AddObject(ModelName, SubItem);
            end
            else
              SubItem.Caption := rsUpdateMenu;
            SubItem.Hint := ModelName;
            SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating and not IsTesting;
            SubItem.OnClick := @MenuUpdateClick;
            ModelItem.Add(SubItem);

            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Hint := ModelName;
            if IsTesting then
            begin
              SubItem.Caption := Format(rsTestingPercent, [StrToIntDef(FTestingProgress.Values[ModelName], 0)]);
              SubItem.Enabled := False;
              FTestSubItems.AddObject(ModelName, SubItem);
            end
            else
            begin
              SubItem.Caption := rsTestMenu;
              SubItem.Enabled := not IsAnyTesting and not IsStarting and not IsUpdating;
              SubItem.OnClick := @MenuTestClick;
            end;
            ModelItem.Add(SubItem);

            // Separator before model information
            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := '-';
            ModelItem.Add(SubItem);

            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := rsCopyNameMenu;
            SubItem.Hint := ModelName;
            SubItem.OnClick := @MenuCopyNameClick;
            ModelItem.Add(SubItem);

            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := rsRenameAliasMenu;
            SubItem.Hint := ModelName;
            SubItem.OnClick := @MenuRenameAliasClick;
            ModelItem.Add(SubItem);

            // Add the group assignment command
            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := rsMoveToGroupMenu;
            SubItem.Hint := ModelName;
            SubItem.OnClick := @MenuMoveToGroupClick;
            ModelItem.Add(SubItem);

            // Add the favorite toggle command
            SubItem := TMenuItem.Create(ModelItem);
            if IsFavorite then
              SubItem.Caption := rsRemoveFromFavoritesMenu
            else
              SubItem.Caption := rsAddToFavoritesMenu;
            SubItem.Hint := ModelName;
            SubItem.OnClick := @MenuFavoriteClick;
            ModelItem.Add(SubItem);

            SubItem := TMenuItem.Create(ModelItem);
            SubItem.Caption := rsInfoMenu;
            SubItem.Hint := ModelName;
            SubItem.OnClick := @MenuInfoClick;
            ModelItem.Add(SubItem);

            // Add the model to its group or directly to the root menu
            GroupName := Trim(FGroups.Values[ModelName]);
            if GroupName <> string.Empty then
            begin
              GroupIndex := GroupItems.IndexOf(GroupName);
              if GroupIndex < 0 then
              begin
                GroupItem := TMenuItem.Create(FPopupMenu);
                GroupItem.Caption := GroupName;
                GroupItem.Tag := TAG_GROUP;
                GroupItems.AddObject(GroupName, GroupItem);
              end
              else
                GroupItem := TMenuItem(GroupItems.Objects[GroupIndex]);

              GroupItem.Add(ModelItem);
            end
            else
            begin
              FPopupMenu.Items.Insert(InsertPos, ModelItem);
              Inc(InsertPos);
            end;
          end;

          // Insert group menus after ungrouped models
          for I := 0 to GroupItems.Count - 1 do
          begin
            GroupItem := TMenuItem(GroupItems.Objects[I]);
            FPopupMenu.Items.Insert(InsertPos, GroupItem);
            Inc(InsertPos);
          end;
        finally
          ModelList.Free;
          GroupItems.Free;
        end;

        // Loading models (pulling) with live percent and cancellation
        for I := 0 to FLoadingModels.Count - 1 do
        begin
          ModelName := FLoadingModels[I];
          ModelItem := TMenuItem.Create(FPopupMenu);
          ModelItem.Caption := Format(rsLoadingModel, [ModelName]);
          ModelItem.Tag := TAG_LOADING;
          ModelItem.Hint := ModelName;

          ProgIdx := FPullProgress.IndexOfName(ModelName);
          Pct := 0;
          if ProgIdx >= 0 then
            Pct := StrToIntDef(FPullProgress.ValueFromIndex[ProgIdx], 0);

          SubItem := TMenuItem.Create(ModelItem);
          SubItem.Caption := Format(rsLoadingPercent, [Pct]);
          SubItem.Enabled := False;
          ModelItem.Add(SubItem);
          FLoadingSubItems.AddObject(ModelName, SubItem);

          SubItem := TMenuItem.Create(ModelItem);
          SubItem.Caption := rsCancelPullMenu;
          SubItem.Hint := ModelName;
          SubItem.OnClick := @MenuCancelPullClick;
          ModelItem.Add(SubItem);

          SubItem := TMenuItem.Create(ModelItem);
          SubItem.Caption := '-';
          ModelItem.Add(SubItem);

          SubItem := TMenuItem.Create(ModelItem);
          SubItem.Caption := rsCopyNameMenu;
          SubItem.Hint := ModelName;
          SubItem.OnClick := @MenuCopyNameClick;
          ModelItem.Add(SubItem);

          FPopupMenu.Items.Insert(InsertPos, ModelItem);
          Inc(InsertPos);
        end;

        if HasModels then
          HasContentAbove := True;
      end;
    end
    else
    begin
      // Not connected yet: show a retry hint only when no attempt is running.
      // While connecting, the Connect item itself becomes the "Connecting..."
      // indicator, so there is nothing to add here.
      if (not FConnecting) and (msConnect in FMenuSections) then
      begin
        ModelItem := TMenuItem.Create(FPopupMenu);
        ModelItem.Tag := TAG_LOADING;
        ModelItem.Caption := rsDisconnectedStatus;
        ModelItem.OnClick := @MenuReconnectClick;
        FPopupMenu.Items.Insert(InsertPos, ModelItem);
        Inc(InsertPos);
        HasContentAbove := True;
      end;
    end;
  end;

  // Separator between the content block and the connection block
  if HasContentAbove then
  begin
    ModelItem := TMenuItem.Create(FPopupMenu);
    ModelItem.Caption := '-';
    ModelItem.Tag := TAG_SEPARATOR;
    FPopupMenu.Items.Insert(InsertPos, ModelItem);
    Inc(InsertPos);
  end;

  // Server item is always visible for hot switching, placed above Connect
  if msServer in FMenuSections then
  begin
    ModelItem := TMenuItem.Create(FPopupMenu);
    ModelItem.Caption := rsServerMenu;
    ModelItem.Tag := TAG_SERVER;
    ModelItem.OnClick := @MenuServerClick;
    FPopupMenu.Items.Insert(InsertPos, ModelItem);
    Inc(InsertPos);
  end;

  // Connect item: turns into a disabled "Connecting..." label only during
  // the initial connection; a background refresh of an already-connected
  // manager keeps showing "Connect" (disabled) to avoid a visual flicker
  if msConnect in FMenuSections then
  begin
    ModelItem := TMenuItem.Create(FPopupMenu);
    ModelItem.Tag := TAG_CONNECTION;
    if FConnecting and (not FConnected) then
    begin
      ModelItem.Caption := rsConnectingStatus;
      ModelItem.Enabled := False;
    end
    else
    begin
      ModelItem.Caption := rsConnectMenu;
      ModelItem.Enabled := not FActive;
      ModelItem.OnClick := @MenuConnectClick;
    end;
    FPopupMenu.Items.Insert(InsertPos, ModelItem);
    Inc(InsertPos);

    // Disconnect is enabled only while the manager is active
    ModelItem := TMenuItem.Create(FPopupMenu);
    ModelItem.Caption := rsDisconnectMenu;
    ModelItem.Tag := TAG_CONNECTION;
    ModelItem.Enabled := FActive;
    ModelItem.OnClick := @MenuDisconnectClick;
    FPopupMenu.Items.Insert(InsertPos, ModelItem);
    Inc(InsertPos);
  end;

  // Separator between our block and user-owned items at the bottom
  ModelItem := TMenuItem.Create(FPopupMenu);
  ModelItem.Caption := '-';
  ModelItem.Tag := TAG_SEPARATOR;
  FPopupMenu.Items.Insert(InsertPos, ModelItem);

  if Assigned(FOnMenuUpdated) then
  try
    FOnMenuUpdated(Self, FPopupMenu);
  except
    ; // Ignore user handler exceptions
  end;
end;

procedure TCustomOllamaManager.ProgressTimerTick(Sender: TObject);
var
  I, Pct, Idx: integer;
  AName: string;
  SubItem: TMenuItem;
begin
  if FShutdown then
    Exit;

  if (FStartingModels.Count = 0) and (FTestingModels.Count = 0) then
  begin
    if Assigned(FProgressTimer) then
      FProgressTimer.Enabled := False;
    Exit;
  end;

  // Update model start progress
  for I := 0 to FStartingModels.Count - 1 do
  begin
    AName := FStartingModels[I];
    Pct := StrToIntDef(FStartingProgress.Values[AName], 0);

    if Pct < 100 then
    begin
      Inc(Pct, 2);
      if Pct > 100 then
        Pct := 100;
      FStartingProgress.Values[AName] := IntToStr(Pct);
    end;

    if not Assigned(FPopupMenu) then
      Continue;

    Idx := FStartSubItems.IndexOf(AName);
    if Idx < 0 then
      Continue;

    SubItem := TMenuItem(FStartSubItems.Objects[Idx]);
    if Assigned(SubItem) then
      SubItem.Caption := Format(rsStartingPercent, [Pct]);
  end;

  // Update model test progress
  for I := 0 to FTestingModels.Count - 1 do
  begin
    AName := FTestingModels[I];
    Pct := StrToIntDef(FTestingProgress.Values[AName], 0);

    if Pct < 99 then
    begin
      Inc(Pct, 2);
      if Pct > 99 then
        Pct := 99;
      FTestingProgress.Values[AName] := IntToStr(Pct);
    end;

    if not Assigned(FPopupMenu) then
      Continue;

    Idx := FTestSubItems.IndexOf(AName);
    if Idx < 0 then
      Continue;

    SubItem := TMenuItem(FTestSubItems.Objects[Idx]);
    if Assigned(SubItem) then
      SubItem.Caption := Format(rsTestingPercent, [Pct]);
  end;
end;

procedure TCustomOllamaManager.RefreshModels;
begin
  // Explicit refresh is allowed even when automatic manager features are disabled
  BeginConnect(True);
end;

function TCustomOllamaManager.ParseModels(const JsonStr: string; ADetails: TStringList): TStringList;
var
  Data: TJSONData;
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: integer;
  AName: string;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;

  if Assigned(ADetails) then
    ADetails.Clear;

  if Trim(JsonStr) = '' then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(JsonStr);
      if Data.JSONType <> jtObject then
        Exit;
      Arr := TJSONObject(Data).Arrays['models'];
      if not Assigned(Arr) then
        Exit;

      for I := 0 to Arr.Count - 1 do
      begin
        Obj := Arr.Objects[I];
        AName := Obj.Get('name', '');
        if AName = '' then
          AName := Obj.Get('model', '');
        if AName <> '' then
        begin
          Result.Add(AName);
          if Assigned(ADetails) then
            ADetails.Values[AName] := Obj.AsJSON;
        end;
      end;
    except
      ; // Invalid JSON - return whatever was parsed so far
    end;
  finally
    Data.Free;
  end;
end;

function TCustomOllamaManager.ValidateModelsJson(const JsonStr: string): boolean;
var
  Data, ModelsData, ItemData: TJSONData;
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: integer;
  ModelName: string;
begin
  Result := False;
  Data := nil;

  try
    Data := GetJSON(JsonStr);

    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit;

    ModelsData := TJSONObject(Data).Find('models');
    if (not Assigned(ModelsData)) or (ModelsData.JSONType <> jtArray) then
      Exit;

    Arr := TJSONArray(ModelsData);

    for I := 0 to Arr.Count - 1 do
    begin
      ItemData := Arr.Items[I];

      if (ItemData = nil) or (ItemData.JSONType <> jtObject) then
        Exit;

      Obj := TJSONObject(ItemData);
      ModelName := Obj.Get('name', '');

      if ModelName = '' then
        ModelName := Obj.Get('model', '');

      if ModelName = '' then
        Exit;
    end;

    Result := True;
  except
    Result := False;
  end;

  Data.Free;
end;

function TCustomOllamaManager.IsCloudModel(const ModelName: string): boolean;
begin
  Result := ModelName.EndsWith('-cloud') or ModelName.EndsWith(':cloud');
end;

function TCustomOllamaManager.ParseModelParameters(const ShowJson: string): TStringList;
var
  Data: TJSONData;
  Lines: TStringList;
  I, P: integer;
  Line, ParamName, ParamValue: string;

  procedure AddJsonFields(AData: TJSONData; const APath: string);
  var
    I: integer;
    Key: string;
    Item: TJSONData;
  begin
    if AData = nil then
      Exit;

    if AData.JSONType = jtObject then
    begin
      for I := 0 to TJSONObject(AData).Count - 1 do
      begin
        Key := TJSONObject(AData).Names[I];
        Item := TJSONObject(AData).Items[I];

        if APath = string.Empty then
          AddJsonFields(Item, Key)
        else
          AddJsonFields(Item, APath + '.' + Key);
      end;
    end
    else if AData.JSONType = jtArray then
      Result.Add(APath + '=' + AData.AsJSON)
    else
      Result.Add(APath + '=' + AData.AsString);
  end;

begin
  Result := TStringList.Create;
  Result.NameValueSeparator := '=';

  Data := nil;
  Lines := nil;
  try
    try
      Data := GetJSON(ShowJson);

      if (Data = nil) or (Data.JSONType <> jtObject) then
        Exit;

      // Extract all fields except parameters, which are parsed separately
      for I := 0 to TJSONObject(Data).Count - 1 do
      begin
        if TJSONObject(Data).Names[I] <> 'parameters' then
          AddJsonFields(TJSONObject(Data).Items[I], TJSONObject(Data).Names[I]);
      end;

      // Parse model parameters into individual name-value pairs
      Lines := TStringList.Create;
      Lines.Text := TJSONObject(Data).Get('parameters', string.Empty);

      for I := 0 to Lines.Count - 1 do
      begin
        Line := Trim(Lines[I]);
        if Line = string.Empty then
          Continue;

        P := 1;
        while (P <= Length(Line)) and (Line[P] <> ' ') and (Line[P] <> #9) do
          Inc(P);

        ParamName := Copy(Line, 1, P - 1);
        ParamValue := Trim(Copy(Line, P + 1, MaxInt));

        if ParamName <> string.Empty then
          Result.Add('parameters.' + ParamName + '=' + ParamValue);
      end;
    except
      Result.Clear;
    end;
  finally
    Lines.Free;
    Data.Free;
  end;
end;

function TCustomOllamaManager.BuildModelInfo(const ModelName: string): TStringList;
var
  SL, ModelParameters: TStringList;
  ShowJson, PsJson: string;
  ShowData, PsData: TJSONData;
  Details: TJSONObject;
  PsObj: TJSONObject;
  Idx, VRAMPct: integer;
  ModelSize: int64;
  ModelData: TJSONData;
  FractionPos, TimeZonePos, I: integer;
  DisplayExpiresAt: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
  Family, ParamSize, Quant, Fmt, ModifiedAt, ExpiresAt: string;
  CapabilitiesText, ThinkingText, ThinkingDefault: string;
  CapabilitiesData, CapabilityData, ThinkingData, ThinkingValues, ThinkingDefaultData: TJSONData;
  ThinkingIndex: integer;
  SizeTotal, SizeVram, CtxLen: int64;
  Found: boolean;

// Add a formatted information line as a name-value pair
  procedure AddInfoLine(const ALine: string);
  var
    P: integer;
  begin
    P := Pos(':', ALine);
    if P > 0 then
      SL.Add(Trim(Copy(ALine, 1, P - 1)) + '=' + Trim(Copy(ALine, P + 1, MaxInt)))
    else if Trim(ALine) <> string.Empty then
      SL.Add(Trim(ALine) + '=');
  end;

begin
  Result := nil;
  SL := TStringList.Create;
  try
    SL.NameValueSeparator := '=';
    SL.Add(rsInfoModelName + '=' + ModelName);

    if IsCloudModel(ModelName) then
      AddInfoLine(rsInfoCloudModel);

    // Display model size from the cached /api/tags response
    Idx := FInstalledDetails.IndexOfName(ModelName);
    if Idx >= 0 then
    begin
      ModelData := nil;
      try
        ModelData := GetJSON(FInstalledDetails.ValueFromIndex[Idx]);
        if ModelData.JSONType = jtObject then
        begin
          ModelSize := TJSONObject(ModelData).Get('size', int64(0));
          if ModelSize > 0 then
            AddInfoLine(Format(rsInfoModelSize, [BytesToHuman(ModelSize)]));
        end;
      finally
        ModelData.Free;
      end;
    end;

    // Fetch metadata from /api/show
    ShowJson := ApiPost('/api/show', Format('{"name":"%s"}', [ModelName]), Kind, ErrMsg);
    if Kind = oekNone then
    begin
      ShowData := nil;
      try
        try
          ShowData := GetJSON(ShowJson);
          if ShowData.JSONType = jtObject then
          begin
            Details := TJSONObject(ShowData).Objects['details'];
            if Assigned(Details) then
            begin
              Fmt := Details.Get('format', '');
              Family := Details.Get('family', '');
              ParamSize := Details.Get('parameter_size', '');
              Quant := Details.Get('quantization_level', '');
              if Fmt <> string.Empty then
                AddInfoLine(Format(rsInfoFormat, [Fmt]));
              if Family <> string.Empty then
                AddInfoLine(Format(rsInfoFamily, [Family]));
              if ParamSize <> string.Empty then
                AddInfoLine(Format(rsInfoParameters, [ParamSize]));
              if Quant <> string.Empty then
                AddInfoLine(Format(rsInfoQuantization, [Quant]));
            end;

            // Display model capabilities
            CapabilitiesData := TJSONObject(ShowData).Find('capabilities');
            if (CapabilitiesData <> nil) and (CapabilitiesData.JSONType = jtArray) then
            begin
              CapabilitiesText := string.Empty;
              for ThinkingIndex := 0 to TJSONArray(CapabilitiesData).Count - 1 do
              begin
                CapabilityData := TJSONArray(CapabilitiesData).Items[ThinkingIndex];
                if CapabilitiesText <> string.Empty then
                  CapabilitiesText := CapabilitiesText + ', ';
                CapabilitiesText := CapabilitiesText + CapabilityData.AsString;
              end;

              if CapabilitiesText <> string.Empty then
                AddInfoLine(Format(rsInfoCapabilities, [CapabilitiesText]));
            end;

            // Display supported thinking modes
            ThinkingData := TJSONObject(ShowData).Find('thinking');
            ThinkingValues := nil;
            ThinkingDefaultData := nil;

            if (ThinkingData <> nil) and (ThinkingData.JSONType = jtObject) then
            begin
              ThinkingValues := TJSONObject(ThinkingData).Find('values');
              ThinkingDefaultData := TJSONObject(ThinkingData).Find('default');

              if (ThinkingValues <> nil) and (ThinkingValues.JSONType = jtArray) then
              begin
                if (TJSONArray(ThinkingValues).Count = 1) and (TJSONArray(ThinkingValues).Items[0].JSONType =
                  jtBoolean) and (not TJSONArray(ThinkingValues).Items[0].AsBoolean) then
                  AddInfoLine(rsInfoThinkingUnsupported)
                else
                begin
                  ThinkingText := string.Empty;
                  for ThinkingIndex := 0 to TJSONArray(ThinkingValues).Count - 1 do
                  begin
                    if ThinkingText <> string.Empty then
                      ThinkingText := ThinkingText + ', ';

                    if TJSONArray(ThinkingValues).Items[ThinkingIndex].JSONType = jtBoolean then
                    begin
                      if TJSONArray(ThinkingValues).Items[ThinkingIndex].AsBoolean then
                        ThinkingText := ThinkingText + 'on'
                      else
                        ThinkingText := ThinkingText + 'off';
                    end
                    else
                      ThinkingText := ThinkingText + TJSONArray(ThinkingValues).Items[ThinkingIndex].AsString;
                  end;

                  if ThinkingText <> string.Empty then
                  begin
                    AddInfoLine('Thinking modes: ' + ThinkingText);

                    if ThinkingDefaultData <> nil then
                    begin
                      if ThinkingDefaultData.JSONType = jtString then
                        ThinkingDefault := ThinkingDefaultData.AsString
                      else if ThinkingDefaultData.JSONType = jtBoolean then
                      begin
                        if ThinkingDefaultData.AsBoolean then
                          ThinkingDefault := 'on'
                        else
                          ThinkingDefault := 'off';
                      end
                      else
                        ThinkingDefault := ThinkingDefaultData.AsJSON;

                      AddInfoLine('Thinking default: ' + ThinkingDefault);
                    end;
                  end;
                end;
              end
              else if Pos(', thinking', ', ' + CapabilitiesText) > 0 then
                AddInfoLine(rsInfoThinkingModesUnknown);
            end
            else if Pos(', thinking', ', ' + CapabilitiesText) > 0 then
              AddInfoLine(rsInfoThinkingModesUnknown);

            ModifiedAt := TJSONObject(ShowData).Get('modified_at', '');
            if ModifiedAt <> string.Empty then
              AddInfoLine(Format(rsInfoModified, [ModifiedAt]));
          end;
        except
          on E: Exception do
            AddInfoLine(Format(rsInfoMetadataError, [E.Message]));
        end;
      finally
        ShowData.Free;
      end;
    end
    else
      AddInfoLine(Format(rsInfoMetadataError, [ErrMsg]));

    AddInfoLine(rsInfoRunningHeader);

    // Look up running details cached by the background refresh
    Found := False;
    Idx := FRunningDetails.IndexOfName(ModelName);
    if Idx >= 0 then
    begin
      PsJson := FRunningDetails.ValueFromIndex[Idx];
      PsData := nil;
      try
        try
          PsData := GetJSON(PsJson);
          if PsData.JSONType = jtObject then
          begin
            PsObj := TJSONObject(PsData);
            SizeTotal := PsObj.Get('size', int64(0));
            SizeVram := PsObj.Get('size_vram', int64(0));
            CtxLen := PsObj.Get('context_length', int64(0));
            ExpiresAt := PsObj.Get('expires_at', '');
            AddInfoLine(Format(rsInfoStatus, [rsInfoStatusLoaded]));
            if SizeTotal > 0 then
              AddInfoLine(Format(rsInfoTotalMemory, [BytesToHuman(SizeTotal)]));
            if SizeVram > 0 then
            begin
              if SizeTotal > 0 then
                VRAMPct := Round(SizeVram * 100 / SizeTotal)
              else
                VRAMPct := 0;
              AddInfoLine(Format(rsInfoVram, [BytesToHuman(SizeVram), VRAMPct]));
            end;
            if CtxLen > 0 then
              AddInfoLine(Format(rsInfoContextLength, [CtxLen]));
            if ExpiresAt <> string.Empty then
            begin
              // Limit fractional seconds to milliseconds for FPC compatibility
              DisplayExpiresAt := ExpiresAt;
              FractionPos := Pos('.', DisplayExpiresAt);
              if FractionPos > 0 then
              begin
                TimeZonePos := Length(DisplayExpiresAt) + 1;
                for I := FractionPos + 1 to Length(DisplayExpiresAt) do
                  if (DisplayExpiresAt[I] = '+') or (DisplayExpiresAt[I] = '-') or (DisplayExpiresAt[I] = 'Z') then
                  begin
                    TimeZonePos := I;
                    Break;
                  end;

                if TimeZonePos - FractionPos - 1 > 3 then
                  DisplayExpiresAt :=
                    Copy(DisplayExpiresAt, 1, FractionPos + 3) + Copy(DisplayExpiresAt, TimeZonePos, MaxInt);
              end;

              if Copy(ExpiresAt, 1, 4) = '2319' then
                AddInfoLine(Format(rsInfoUnloadsAt, [rsKeepAliveForever]))
              else
                AddInfoLine(Format(rsInfoUnloadsAt, [DateTimeToStr(ISO8601ToDate(DisplayExpiresAt, False))]));
            end;
            Found := True;
          end;
        except
          ; // Invalid cached JSON, treat as not loaded
        end;
      finally
        PsData.Free;
      end;
    end;

    if not Found then
      AddInfoLine(Format(rsInfoStatus, [rsInfoStatusNotLoaded]));

    // Append model parameters after the Running section
    ModelParameters := ParseModelParameters(ShowJson);
    try
      if ModelParameters.Count > 0 then
      begin
        SL.Add(rsInfoModelParameters + '=');
        SL.AddStrings(ModelParameters);
      end;
    finally
      ModelParameters.Free;
    end;

    Result := SL;
    SL := nil;
  finally
    SL.Free;
  end;
end;

function TCustomOllamaManager.DoRequest(AMethod: TWebMethod; const Endpoint, JsonBody: string;
  out Kind: TOllamaErrorKind; out ErrorMsg: string; ARequestTimeout: integer): string;
const
  // Connection and timeout failures are retried, HTTP errors are not
  MAX_ATTEMPTS = 3;
var
  Headers: TStringList;
  ResponseHeaders: TStringList;
  Cookies: TStringList;
  Err: boolean;
  SockErr: boolean;
  Tm: TTimeout;
  HTTP: TNetworkHTTP;
  ContentType: string;
  ErrJSON: TJSONData;
  ErrTxt: string;
  Attempt: integer;
  Success: boolean;
begin
  Kind := oekNone;
  ErrorMsg := '';
  Result := '';

  if FShutdown then
  begin
    Kind := oekCancelled;
    ErrorMsg := rsConnectionError;
    Exit;
  end;

  Headers := TStringList.Create;
  Cookies := TStringList.Create;
  ResponseHeaders := nil;
  HTTP := nil;

  Tm.Connection := FConnectionTimeout;
  if ARequestTimeout > 0 then
    Tm.Request := ARequestTimeout
  else
    Tm.Request := FRequestTimeout;

  if AMethod = wmPost then
    ContentType := 'application/json'
  else
    ContentType := '';

  try
    for Attempt := 1 to MAX_ATTEMPTS do
    begin
      // Reset resources from the previous attempt before retrying
      FreeAndNil(HTTP);
      FreeAndNil(ResponseHeaders);
      Kind := oekNone;
      ErrorMsg := '';
      Result := '';
      Success := False;
      try
        Result := TNetwork.WebRequest(AMethod, FBaseURL + Endpoint, JsonBody, Headers, 'OllamaManager/1.0',
          ContentType, 'application/json', False, Default(TProxy), Tm, Cookies, ResponseHeaders, Err, HTTP);

        if not Err then
        begin
          Success := True;
          Break;
        end;

        // Socket errors take priority over HTTP code classification
        SockErr := (HTTP <> nil) and (HTTP.LastError <> 0);
        if SockErr then
          Kind := oekConnection
        else if (HTTP <> nil) and (HTTP.ResultCode <> 0) then
          Kind := ClassifyHttp(HTTP.ResultCode)
        else
          Kind := oekConnection;

        // Try to extract the "error" field from a JSON error body
        if Result.IsJson then
        begin
          ErrJSON := nil;
          try
            try
              ErrJSON := GetJSON(Result);
              if (ErrJSON <> nil) and (ErrJSON.JSONType = jtObject) then
              begin
                ErrTxt := TJSONObject(ErrJSON).Get('error', '');
                if ErrTxt <> '' then
                  ErrorMsg := ErrTxt
                else
                  ErrorMsg := Result;
              end
              else
                ErrorMsg := Result;
            except
              ErrorMsg := Result;
            end;
          finally
            ErrJSON.Free;
          end;
        end
        else
          ErrorMsg := Result;

        ErrorMsg := Trim(ErrorMsg);
        if ErrorMsg = '' then
        begin
          if SockErr then
            ErrorMsg := Format('Socket error %d: %s', [HTTP.LastError, Trim(HTTP.LastErrorDesc)])
          else if (HTTP <> nil) and (HTTP.ResultCode <> 0) then
            ErrorMsg := Format(rsHttpError, [HTTP.ResultCode, Trim(HTTP.ResultString)])
          else
            ErrorMsg := rsConnectionError;
          if Trim(ErrorMsg) = '' then
            ErrorMsg := 'Empty error response from server';
        end;
        Result := '';

        // Retry only connection and timeout failures, HTTP errors are final
        if not (Kind in [oekConnection, oekTimeout]) then
          Break;
        if Attempt = MAX_ATTEMPTS then
          Break;
        Sleep(200 * Attempt);
      except
        on E: Exception do
        begin
          Kind := oekConnection;
          ErrorMsg := E.Message;
          Result := '';
          if Attempt = MAX_ATTEMPTS then
            Break;
          Sleep(200 * Attempt);
        end;
      end;
    end;

    // Defensive net in case the loop finished without an explicit error
    if (not Success) and (Kind = oekNone) then
    begin
      Kind := oekConnection;
      if ErrorMsg = '' then
        ErrorMsg := rsConnectionError;
    end;
  finally
    Headers.Free;
    Cookies.Free;
    ResponseHeaders.Free;
    HTTP.Free;
  end;
end;

function TCustomOllamaManager.ApiGet(const Endpoint: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
begin
  Result := DoRequest(wmGet, Endpoint, '', Kind, ErrorMsg);
end;

function TCustomOllamaManager.ApiPost(const Endpoint, JsonBody: string; out Kind: TOllamaErrorKind;
  out ErrorMsg: string; ARequestTimeout: integer): string;
begin
  Result := DoRequest(wmPost, Endpoint, JsonBody, Kind, ErrorMsg, ARequestTimeout);
end;

function TCustomOllamaManager.RawDelete(const Endpoint, JsonBody: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  HTTP: THTTPSend;
  PostStream: TStringStream;
begin
  Kind := oekNone;
  ErrorMsg := '';
  Result := False;

  if FShutdown then
  begin
    Kind := oekCancelled;
    ErrorMsg := rsConnectionError;
    Exit;
  end;

  HTTP := THTTPSend.Create;
  try
    HTTP.Protocol := '1.1';
    HTTP.MimeType := 'application/json';
    HTTP.Timeout := FRequestTimeout;
    HTTP.Sock.ConnectionTimeout := FConnectionTimeout;

    PostStream := TStringStream.Create(JsonBody, TEncoding.UTF8);
    try
      HTTP.Document.CopyFrom(PostStream, 0);
      HTTP.Document.Position := 0;
    finally
      PostStream.Free;
    end;

    try
      HTTP.HTTPMethod('DELETE', FBaseURL + Endpoint);
    except
      on E: Exception do
      begin
        Kind := oekConnection;
        ErrorMsg := E.Message;
        Exit;
      end;
    end;

    if (HTTP.ResultCode div 100) = 2 then
      Result := True
    else
    begin
      Kind := ClassifyHttp(HTTP.ResultCode);
      ErrorMsg := Format(rsHttpError, [HTTP.ResultCode, HTTP.ResultString]);
    end;
  finally
    HTTP.Free;
  end;
end;

procedure TCustomOllamaManager.MenuPullClick(Sender: TObject);
var
  ModelName: string;
  Items, Values: TStringList;
  I: integer;
begin
  ModelName := string.Empty;

  Items := TStringList.Create;
  Values := TStringList.Create;
  try
    // Populate the model name history
    for I := 0 to FPullHistory.Count - 1 do
    begin
      Items.Add(FPullHistory[I]);
      Values.Add(FPullHistory[I]);
    end;

    if TDialogUtils.ComboQueryLite(rsPullCaption, rsPullPrompt, Items, Values, ModelName, [cqoEditable, cqoAutoComplete]) then
    begin
      ModelName := Trim(ModelName);
      if ModelName <> string.Empty then
        PullModel(ModelName);
    end;
  finally
    Values.Free;
    Items.Free;
  end;
end;

procedure TCustomOllamaManager.MenuUpdateClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  UpdateModel(Item.Hint);
end;

procedure TCustomOllamaManager.MenuStopAllClick(Sender: TObject);
var
  I: integer;
begin
  // Stop all currently running local models
  for I := FRunningModels.Count - 1 downto 0 do
    StopModel(FRunningModels[I]);
end;

procedure TCustomOllamaManager.MenuServerClick(Sender: TObject);
var
  ServerURL: string;
begin
  ServerURL := FBaseURL;
  if TDialogUtils.InputQueryLite(rsServerCaption, rsServerPrompt, ServerURL) then
  begin
    ServerURL := Trim(ServerURL);
    if ServerURL <> '' then
      BaseURL := ServerURL;
  end;
end;

procedure TCustomOllamaManager.MenuStartClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  StartModel(Item.Hint);
end;

procedure TCustomOllamaManager.MenuStopClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  StopModel(Item.Hint);
end;

procedure TCustomOllamaManager.MenuCloneClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName, NewName, ShowJson: string;
  Values, EditedValues, Lines: TStringList;
  Data, ParametersData: TJSONData;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
  I, P, NameIndex: integer;
  Line, ParamName, ParamValue: string;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;

  ShowJson := ShowModel(ModelName, Kind, ErrMsg);
  if Kind <> oekNone then
    Exit;

  Values := TStringList.Create;
  Lines := TStringList.Create;
  EditedValues := nil;
  Data := nil;
  try
    Values.NameValueSeparator := '=';

    // Add the new model name
    Values.Add('name=' + ModelName + '-clone');

    // Add supported Ollama parameters
    Values.Add('num_ctx=');
    Values.Add('num_batch=');
    Values.Add('num_keep=');
    Values.Add('num_predict=');
    Values.Add('num_gpu=');
    Values.Add('main_gpu=');
    Values.Add('num_thread=');
    Values.Add('num_gqa=');
    Values.Add('temperature=');
    Values.Add('top_k=');
    Values.Add('top_p=');
    Values.Add('min_p=');
    Values.Add('typical_p=');
    Values.Add('tfs_z=');
    Values.Add('repeat_last_n=');
    Values.Add('repeat_penalty=');
    Values.Add('presence_penalty=');
    Values.Add('frequency_penalty=');
    Values.Add('mirostat=');
    Values.Add('mirostat_eta=');
    Values.Add('mirostat_tau=');
    Values.Add('seed=');
    Values.Add('stop=');
    Values.Add('numa=');
    Values.Add('use_mmap=');
    Values.Add('use_mlock=');
    Values.Add('low_vram=');
    Values.Add('f16_kv=');
    Values.Add('logits_all=');
    Values.Add('vocab_only=');
    Values.Add('penalize_newline=');

    try
      Data := GetJSON(ShowJson);
      if (Data = nil) or (Data.JSONType <> jtObject) then
        Exit;

      ParametersData := TJSONObject(Data).Find('parameters');

      if (ParametersData <> nil) and (ParametersData.JSONType = jtString) then
      begin
        Lines.Text := ParametersData.AsString;

        // Read configured parameters and update the fixed list
        for I := 0 to Lines.Count - 1 do
        begin
          Line := Trim(Lines[I]);
          if Line = string.Empty then
            Continue;

          P := 1;
          while (P <= Length(Line)) and (Line[P] <> ' ') and (Line[P] <> #9) do
            Inc(P);

          ParamName := Copy(Line, 1, P - 1);
          ParamValue := Trim(Copy(Line, P + 1, MaxInt));

          if (ParamName = string.Empty) or (ParamValue = string.Empty) then
            Continue;

          NameIndex := Values.IndexOfName(ParamName);

          if NameIndex >= 0 then
            Values.ValueFromIndex[NameIndex] := ParamValue
          else
            Values.Add(ParamName + '=' + ParamValue);
        end;
      end;
    except
      on E: Exception do
      begin
        DoError(oekJson, ModelName, E.Message);
        Exit;
      end;
    end;

    EditedValues := TDialogUtils.StringListQueryLite(rsCloneParametersCaption, Values, False, 600, 600,
      180, FInfoGridLineColor, FInfoAlternateColor);

    if not Assigned(EditedValues) then
      Exit;

    // Read the new model name and remove it from the parameters
    NameIndex := EditedValues.IndexOfName('name');
    if NameIndex < 0 then
      Exit;

    NewName := Trim(EditedValues.ValueFromIndex[NameIndex]);
    if NewName = string.Empty then
      Exit;

    EditedValues.Delete(NameIndex);

    CloneModel(ModelName, NewName, EditedValues, Kind, ErrMsg);
  finally
    Data.Free;
    EditedValues.Free;
    Lines.Free;
    Values.Free;
  end;
end;

procedure TCustomOllamaManager.MenuDeleteClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName: string;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;
  if MessageDlg(Format(rsDeleteConfirm, [ModelName]), mtConfirmation, [mbYes, mbNo], 0) = mrYes then
    DeleteModel(ModelName);
end;

procedure TCustomOllamaManager.MenuMoveToGroupClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName, GroupName: string;
  Items, Values: TStringList;
  I: integer;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;
  GroupName := FGroups.Values[ModelName];

  Items := TStringList.Create;
  Values := TStringList.Create;
  try
    // Add the option to remove the model from its group
    Items.Add(rsNoGroup);
    Values.Add(string.Empty);

    // Collect unique existing groups
    for I := 0 to FGroups.Count - 1 do
    begin
      GroupName := Trim(FGroups.ValueFromIndex[I]);
      if (GroupName <> string.Empty) and (Values.IndexOf(GroupName) < 0) then
      begin
        Items.Add(GroupName);
        Values.Add(GroupName);
      end;
    end;

    // Preselect the current group
    GroupName := FGroups.Values[ModelName];

    if TDialogUtils.ComboQueryLite(rsMoveToGroupCaption, rsMoveToGroupPrompt, Items, Values, GroupName,
      [cqoEditable, cqoAutoComplete]) then
    begin
      GroupName := Trim(GroupName);

      if GroupName = string.Empty then
      begin
        // Remove the group assignment
        I := FGroups.IndexOfName(ModelName);
        if I >= 0 then
          FGroups.Delete(I);
      end
      else
        FGroups.Values[ModelName] := GroupName;

      DoSettingsChanged;
      BuildPopupMenu;
    end;
  finally
    Values.Free;
    Items.Free;
  end;
end;

procedure TCustomOllamaManager.MenuFavoriteClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName: string;
  Idx: integer;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;

  Idx := FFavorites.IndexOf(ModelName);

  if Idx >= 0 then
    FFavorites.Delete(Idx)
  else
    FFavorites.Add(ModelName);

  DoSettingsChanged;
  BuildPopupMenu;
end;

procedure TCustomOllamaManager.MenuCopyNameClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  Clipboard.AsText := Item.Hint;
end;

procedure TCustomOllamaManager.MenuRenameAliasClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName, AliasName: string;
  Idx: integer;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;
  AliasName := FModelAliases.Values[ModelName];

  if AliasName = string.Empty then
    AliasName := ModelName;

  if not TDialogUtils.InputQueryLite(rsRenameAliasCaption, rsRenameAliasPrompt, AliasName) then
    Exit;

  AliasName := Trim(AliasName);
  Idx := FModelAliases.IndexOfName(ModelName);

  if AliasName = string.Empty then
  begin
    if Idx >= 0 then
      FModelAliases.Delete(Idx);
  end
  else
    FModelAliases.Values[ModelName] := AliasName;

  DoSettingsChanged;
  BuildPopupMenu;
end;

procedure TCustomOllamaManager.MenuInfoClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName: string;
  Values, ResultValues: TStringList;
begin
  Item := TMenuItem(Sender);
  ModelName := Item.Hint;

  Values := nil;
  try
    try
      Values := BuildModelInfo(ModelName);
    except
      on E: Exception do
      begin
        DoError(oekUnknown, ModelName, E.Message);
        Exit;
      end;
    end;

    ResultValues := TDialogUtils.StringListQueryLite(ModelName, Values, True, 600, 470, 180, FInfoGridLineColor, FInfoAlternateColor);
    ResultValues.Free;
  finally
    Values.Free;
  end;
end;

procedure TCustomOllamaManager.MenuReconnectClick(Sender: TObject);
begin
  BeginConnect;
end;

procedure TCustomOllamaManager.MenuConnectClick(Sender: TObject);
begin
  if not FActive then
    SetActive(True)
  else
    BeginConnect;
end;

procedure TCustomOllamaManager.MenuDisconnectClick(Sender: TObject);
begin
  SetActive(False);
end;

procedure TCustomOllamaManager.MenuKeepAliveClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  KeepAlive := Item.Tag;
  BuildPopupMenu;
end;

procedure TCustomOllamaManager.MenuCancelPullClick(Sender: TObject);
var
  Item: TMenuItem;
begin
  Item := TMenuItem(Sender);
  CancelPullModel(Item.Hint);
end;

procedure TCustomOllamaManager.MenuTestClick(Sender: TObject);
var
  Item: TMenuItem;
  ModelName: string;
begin
  if FShutdown or (FTestingModels.Count > 0) then
    Exit;

  Item := TMenuItem(Sender);
  ModelName := Item.Hint;

  if (FStartingModels.IndexOf(ModelName) >= 0) or (FLoadingModels.IndexOf(ModelName) >= 0) or
    (FUpdatingModels.IndexOf(ModelName) >= 0) then
    Exit;

  FTestingModels.Add(ModelName);
  FTestingProgress.Values[ModelName] := '0';

  if Assigned(FOnModelTesting) then
    FOnModelTesting(Self, ModelName);

  if Assigned(FPopupMenu) then
    BuildPopupMenu;

  if Assigned(FProgressTimer) and not FProgressTimer.Enabled then
    FProgressTimer.Enabled := True;

  TOllamaBgThread.Create(Self, boTest, ModelName);
end;

procedure TCustomOllamaManager.PullModel(const ModelName: string);
var
  Idx: integer;
begin
  if FShutdown then
    Exit;
  if FLoadingModels.IndexOf(ModelName) >= 0 then
    Exit;

  FLoadingModels.Add(ModelName);

  // Move the model name to the top of the pull history
  Idx := FPullHistory.IndexOf(ModelName);
  if Idx <> 0 then
  begin
    if Idx >= 0 then
      FPullHistory.Delete(Idx);
    FPullHistory.Insert(0, ModelName);
    DoSettingsChanged;
  end;

  // Clear any stale progress so the caption starts without percent
  Idx := FPullProgress.IndexOfName(ModelName);
  if Idx >= 0 then
    FPullProgress.Delete(Idx);
  if Assigned(FPopupMenu) then
    BuildPopupMenu;
  TOllamaBgThread.Create(Self, boPull, ModelName);
end;

procedure TCustomOllamaManager.CancelPullModel(const ModelName: string);
var
  I: integer;
  Thread: TOllamaBgThread;
begin
  if FShutdown then
    Exit;

  // Request cancellation of the matching pull thread
  for I := 0 to FActiveThreads.Count - 1 do
  begin
    Thread := TOllamaBgThread(FActiveThreads[I]);
    if (Thread.FOp = boPull) and (Thread.FModelName = ModelName) then
    begin
      Thread.Cancelled := True;
      Exit;
    end;
  end;
end;

procedure TCustomOllamaManager.DeleteModel(const ModelName: string);
var
  JsonBody: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
  Idx: integer;
begin
  if FShutdown then
    Exit;

  JsonBody := Format('{"name":"%s"}', [ModelName]);
  if not RawDelete('/api/delete', JsonBody, Kind, ErrMsg) then
  begin
    DoError(Kind, ModelName, ErrMsg);
    Exit;
  end;

  // Remove the deleted model from cached lists
  Idx := FInstalledModels.IndexOf(ModelName);
  if Idx >= 0 then
    FInstalledModels.Delete(Idx);

  Idx := FInstalledDetails.IndexOfName(ModelName);
  if Idx >= 0 then
    FInstalledDetails.Delete(Idx);

  Idx := FRunningModels.IndexOf(ModelName);
  if Idx >= 0 then
    FRunningModels.Delete(Idx);

  Idx := FRunningDetails.IndexOfName(ModelName);
  if Idx >= 0 then
    FRunningDetails.Delete(Idx);

  // Clear pending operation state
  Idx := FStartingModels.IndexOf(ModelName);
  if Idx >= 0 then
    FStartingModels.Delete(Idx);

  Idx := FStartingProgress.IndexOfName(ModelName);
  if Idx >= 0 then
    FStartingProgress.Delete(Idx);

  Idx := FInternalModelChanges.IndexOfName(ModelName);
  if Idx >= 0 then
    FInternalModelChanges.Delete(Idx);

  Idx := FStartSubItems.IndexOf(ModelName);
  if Idx >= 0 then
    FStartSubItems.Delete(Idx);

  // Invalidate any refresh started before deletion
  Inc(FConnectGen);
  FConnecting := False;

  if Assigned(FPopupMenu) then
    BuildPopupMenu;

  // Refresh model lists only when a menu or monitoring requires it
  if Assigned(FPopupMenu) or FMonitorModelState then
    BeginConnect;
end;

procedure TCustomOllamaManager.StartModel(const ModelName: string);
begin
  if FShutdown or (FTestingModels.Count > 0) then
    Exit;
  // Cloud models cannot be loaded into local memory; ignore the request
  if IsCloudModel(ModelName) then
    Exit;
  if FStartingModels.IndexOf(ModelName) >= 0 then
    Exit;

  FStartingModels.Add(ModelName);
  FStartingProgress.Values[ModelName] := '0';

  if Assigned(FPopupMenu) then
    BuildPopupMenu;

  if Assigned(FProgressTimer) and not FProgressTimer.Enabled then
    FProgressTimer.Enabled := True;

  FInternalModelChanges.Values[ModelName] := 'Start';
  TOllamaBgThread.Create(Self, boStart, ModelName);
end;

procedure TCustomOllamaManager.StopModel(const ModelName: string);
begin
  if FShutdown or (FTestingModels.Count > 0) then
    Exit;
  // Cloud models are not loaded locally, nothing to unload
  if IsCloudModel(ModelName) then
    Exit;

  FInternalModelChanges.Values[ModelName] := 'Stop';
  TOllamaBgThread.Create(Self, boStop, ModelName);
end;

function TCustomOllamaManager.Generate(const ModelName, Prompt: string): string;
var
  JsonBody: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  JsonBody := Format('{"model":"%s","prompt":"%s","keep_alive":%d,"stream":false%s%s}',
    [ModelName, Prompt.EscapeText, FKeepAlive, BuildOptionsJson, BuildThinkJson(FThinkMode)]);
  Result := ApiPost('/api/generate', JsonBody, Kind, ErrMsg);
  if Kind <> oekNone then
  begin
    DoError(Kind, ModelName, ErrMsg);
    Result := '';
  end;
end;

function TCustomOllamaManager.TestModelInternal(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
var
  Request, Options: TJSONObject;
begin
  Request := TJSONObject.Create;
  Options := TJSONObject.Create;
  try
    Request.Add('model', ModelName);
    Request.Add('prompt',
      'Write a coherent and detailed text about the development of artificial intelligence. ' +
      'Cover its history, major breakthroughs, modern language models, practical applications, ' +
      'technical challenges and future prospects. Write at least 300 words. ' +
      'Use continuous prose and do not produce lists or stop prematurely.');

    Request.Add('keep_alive', FKeepAlive);
    Request.Add('stream', False);

    // Keep benchmark generation length consistent across models
    Options.Add('num_predict', 512);

    if FNumCtx > 0 then
      Options.Add('num_ctx', FNumCtx);

    Request.Add('options', Options);
    Options := nil;

    case FThinkMode of
      otmOn: Request.Add('think', True);
      otmOff: Request.Add('think', False);
      otmLow: Request.Add('think', 'low');
      otmMedium: Request.Add('think', 'medium');
      otmHigh: Request.Add('think', 'high');
      else
        ;
    end;

    Result := ApiPost('/api/generate', Request.AsJSON, Kind, ErrorMsg);

    if Kind <> oekNone then
      Result := string.Empty;
  finally
    Options.Free;
    Request.Free;
  end;
end;

function TCustomOllamaManager.TestModel(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
begin
  Result := TestModelInternal(ModelName, Kind, ErrorMsg);

  if Kind <> oekNone then
    DoError(Kind, ModelName, ErrorMsg);
end;

function TCustomOllamaManager.Chat(const ModelName, UserMessage: string): string;
var
  JsonBody: string;
  Kind: TOllamaErrorKind;
  ErrMsg: string;
begin
  JsonBody := Format('{"model":"%s","messages":[{"role":"user","content":"%s"}],"keep_alive":%d,"stream":false%s%s}',
    [ModelName, UserMessage.EscapeText, FKeepAlive, BuildOptionsJson, BuildThinkJson(FThinkMode)]);
  Result := ApiPost('/api/chat', JsonBody, Kind, ErrMsg);
  if Kind <> oekNone then
  begin
    DoError(Kind, ModelName, ErrMsg);
    Result := '';
  end;
end;

function TCustomOllamaManager.ShowModel(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
var
  JsonBody: string;
begin
  JsonBody := Format('{"name":"%s"}', [ModelName.EscapeText]);
  Result := ApiPost('/api/show', JsonBody, Kind, ErrorMsg);
  if Kind <> oekNone then
  begin
    DoError(Kind, ModelName, ErrorMsg);
    Result := '';
  end;
end;

function TCustomOllamaManager.GetVersion(out Kind: TOllamaErrorKind; out ErrorMsg: string): string;
var
  Data: TJSONData;
begin
  Result := ApiGet('/api/version', Kind, ErrorMsg);
  if Kind <> oekNone then
  begin
    DoError(Kind, '', ErrorMsg);
    Result := '';
    Exit;
  end;
  // Extract version field from the JSON response
  Data := nil;
  try
    try
      Data := GetJSON(Result);
      if (Data <> nil) and (Data.JSONType = jtObject) then
        Result := TJSONObject(Data).Get('version', Result);
    except
      ; // Return raw JSON when parsing fails
    end;
  finally
    Data.Free;
  end;
end;

function TCustomOllamaManager.CopyModel(const Source, Destination: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  JsonBody: string;
begin
  JsonBody := Format('{"source":"%s","destination":"%s"}', [Source.EscapeText, Destination.EscapeText]);
  // Response body is not needed, success is reported through Kind
  ApiPost('/api/copy', JsonBody, Kind, ErrorMsg);
  Result := Kind = oekNone;
  if Kind <> oekNone then
    DoError(Kind, Source, ErrorMsg);
end;

function TCustomOllamaManager.CloneModel(const Source, Destination: string; AParameters: TStrings;
  out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  Request, Params: TJSONObject;
  ParamData: TJSONData;
  I: integer;
  ParamName, ParamValue: string;
begin
  Request := TJSONObject.Create;
  Params := TJSONObject.Create;
  try
    Request.Add('name', Destination);
    Request.Add('from', Source);

    // Add editable model parameters
    if Assigned(AParameters) then
      for I := 0 to AParameters.Count - 1 do
      begin
        ParamName := AParameters.Names[I];
        ParamValue := AParameters.ValueFromIndex[I];

        if (ParamName = string.Empty) or (ParamValue = string.Empty) then
          Continue;

        // Preserve numeric and boolean parameter types
        try
          ParamData := GetJSON(ParamValue);
        except
          ParamData := TJSONString.Create(ParamValue);
        end;

        Params.Add(ParamName, ParamData);
      end;

    Request.Add('parameters', Params);
    Params := nil;
    Request.Add('stream', False);

    ApiPost('/api/create', Request.AsJSON, Kind, ErrorMsg);
    Result := Kind = oekNone;

    if Kind <> oekNone then
      DoError(Kind, Destination, ErrorMsg);
  finally
    Params.Free;
    Request.Free;
  end;
end;

function TCustomOllamaManager.CreateModel(const ModelName, ModelfileContent: string; out Kind: TOllamaErrorKind;
  out ErrorMsg: string): boolean;
var
  JsonBody: string;
begin
  JsonBody := Format('{"name":"%s","modelfile":"%s","stream":false}', [ModelName.EscapeText, ModelfileContent.EscapeText]);
  // Response body is not needed, success is reported through Kind
  ApiPost('/api/create', JsonBody, Kind, ErrorMsg);
  Result := Kind = oekNone;
  if Kind <> oekNone then
    DoError(Kind, ModelName, ErrorMsg);
end;

function TCustomOllamaManager.LoadModelSync(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  JsonBody: string;
begin
  JsonBody := Format('{"model":"%s","prompt":"","keep_alive":%d,"stream":false}', [ModelName.EscapeText, FKeepAlive]);
  // Response body is not needed, success is reported through Kind
  ApiPost('/api/generate', JsonBody, Kind, ErrorMsg);
  Result := Kind = oekNone;
  if Kind <> oekNone then
    DoError(Kind, ModelName, ErrorMsg);
end;

function TCustomOllamaManager.UnloadModelSync(const ModelName: string; out Kind: TOllamaErrorKind; out ErrorMsg: string): boolean;
var
  JsonBody: string;
begin
  JsonBody := Format('{"model":"%s","prompt":"","keep_alive":0,"stream":false}', [ModelName.EscapeText]);
  // Response body is not needed, success is reported through Kind
  ApiPost('/api/generate', JsonBody, Kind, ErrorMsg);
  Result := Kind = oekNone;
  if Kind <> oekNone then
    DoError(Kind, ModelName, ErrorMsg);
end;

procedure TCustomOllamaManager.SetMonitorModelState(const Value: boolean);
begin
  if FMonitorModelState = Value then
    Exit;

  FMonitorModelState := Value;

  // Establish a fresh baseline after monitoring is enabled
  FMonitorInitialized := False;

  if Assigned(FMonitorTimer) then
  begin
    FMonitorTimer.Enabled := Value and FActive;
    if Value then
    begin
      if FConnected then
        FMonitorTimer.Interval := FMonitorInterval
      else
        FMonitorTimer.Interval := MONITOR_RETRY_INTERVAL;
    end;
  end;

  if Value and FActive then
    BeginConnect;
end;

procedure TCustomOllamaManager.SetMonitorInterval(const Value: integer);
begin
  if Value < 500 then
    FMonitorInterval := 500
  else
    FMonitorInterval := Value;

  if Assigned(FMonitorTimer) then
  begin
    if FConnected then
      FMonitorTimer.Interval := FMonitorInterval
    else
      FMonitorTimer.Interval := MONITOR_RETRY_INTERVAL;
  end;
end;

procedure TCustomOllamaManager.MonitorTimerTick(Sender: TObject);
begin
  if FShutdown or not FMonitorModelState or not FActive then
    Exit;

  // Refresh only when no other connection attempt is in progress
  if not FConnecting then
    BeginConnect;
end;

function TCustomOllamaManager.ChatStream(const ModelName, MessagesJson, ToolsJson: string; AOnChunk: TOllamaStreamCallback;
  out AKind: TOllamaErrorKind; out AErrorMsg: string): string;
begin
  Result := ChatStream(ModelName, MessagesJson, ToolsJson, AOnChunk, nil, AKind, AErrorMsg);
end;

function TCustomOllamaManager.ChatStream(const ModelName, MessagesJson, ToolsJson: string;
  AOnContent, AOnThinking: TOllamaStreamCallback; out AKind: TOllamaErrorKind; out AErrorMsg: string): string;
begin
  Result := ChatStream(ModelName, MessagesJson, ToolsJson, AOnContent, AOnThinking, AKind, AErrorMsg, FThinkMode);
end;

function TCustomOllamaManager.ChatStream(const ModelName, MessagesJson, ToolsJson: string;
  AOnContent, AOnThinking: TOllamaStreamCallback; out AKind: TOllamaErrorKind; out AErrorMsg: string;
  AThinkMode: TOllamaThinkMode): string;
var
  JsonBody, ErrFromNetwork, Url, UpperError: string;
  Tm: TTimeout;
  Helper: TOllamaChatStreamHelper;
  HttpPos, HttpCode: integer;
begin
  Result := '';
  AKind := oekNone;
  AErrorMsg := '';
  if Trim(MessagesJson) = '' then
  begin
    AKind := oekUnknown;
    AErrorMsg := 'Empty messages';
    Exit;
  end;

  //jcf:format=off
  if ToolsJson <> '' then
    JsonBody := Format('{"model":"%s","messages":%s,"tools":%s,"keep_alive":%d%s%s,"stream":true}',
      [ModelName, MessagesJson, ToolsJson, FKeepAlive, BuildOptionsJson, BuildThinkJson(AThinkMode)])
  else
    JsonBody := Format('{"model":"%s","messages":%s,"keep_alive":%d%s%s,"stream":true}', [ModelName,
      MessagesJson, FKeepAlive, BuildOptionsJson, BuildThinkJson(AThinkMode)]);
  //jcf:format=on

  Tm.Connection := FConnectionTimeout;
  Tm.Request := FRequestTimeout;
  Url := FBaseURL + '/api/chat';

  Helper := TOllamaChatStreamHelper.Create;
  try
    Helper.Buffer := string.Empty;
    Helper.BufferLength := 0;
    Helper.BufferCapacity := 0;
    Helper.FullFinal := string.Empty;
    Helper.AccumulatedToolCalls := string.Empty;
    Helper.Done := False;
    Helper.Cancelled := False;
    Helper.UserCallback := AOnContent;
    Helper.ThinkingCallback := AOnThinking;
    Helper.LastPromptEvalCachedCount := -1;
    Helper.LastPromptEvalDuration := 0;
    Helper.LastEvalDuration := 0;
    Helper.LastTotalDuration := 0;
    Helper.LastLoadDuration := 0;

    ErrFromNetwork := '';
    if not TNetwork.WebStreamRequest(wmPost, Url, JsonBody, nil, 'OllamaManager/1.0', 'application/json',
      'application/json', Tm, @Helper.HandleRaw, ErrFromNetwork) then
    begin
      AKind := oekConnection;
      UpperError := UpperCase(ErrFromNetwork);
      HttpPos := Pos('HTTP ', UpperError);
      if HttpPos > 0 then
      begin
        HttpCode := StrToIntDef(Copy(UpperError, HttpPos + 5, 3), 0);
        if (HttpCode >= 400) and (HttpCode < 600) then
          AKind := ClassifyHttp(HttpCode);
      end;

      if (Pos('TIMEOUT', UpperError) > 0) or (Pos('TIMED OUT', UpperError) > 0) then
        AKind := oekTimeout;

      AErrorMsg := Format('POST %s, model="%s", request_bytes=%d: %s', [Url, ModelName, Length(JsonBody), Trim(ErrFromNetwork)]);
      if AErrorMsg = '' then
        AErrorMsg := 'Streaming request failed';

      DoError(AKind, ModelName, AErrorMsg);
      Exit;
    end;

    if Helper.Cancelled and not Helper.Done then
    begin
      AKind := oekCancelled;
      AErrorMsg := 'Cancelled by user';
      Exit;
    end;

    // Log incomplete streams as connection errors so the agent can retry
    if not Helper.Done then
    begin
      AErrorMsg := Format('Incomplete stream: done=%s, buffer=%d, final=%d, tool_calls=%d, request_bytes=%d, error="%s"',
        [BoolToStr(Helper.Done, True), Helper.BufferLength, Length(Helper.FullFinal), Length(Helper.AccumulatedToolCalls),
        Length(JsonBody), Trim(ErrFromNetwork)]);
      AKind := oekConnection;
      Exit;
    end;

    // Store usage statistics reported by the server
    FLastPromptEvalCount := Helper.LastPromptEvalCount;
    FLastEvalCount := Helper.LastEvalCount;
    FLastPromptEvalCachedCount := Helper.LastPromptEvalCachedCount;
    FLastPromptEvalDuration := Helper.LastPromptEvalDuration;
    FLastEvalDuration := Helper.LastEvalDuration;
    FLastTotalDuration := Helper.LastTotalDuration;
    FLastLoadDuration := Helper.LastLoadDuration;

    FLastRequestStats := Format('prompt=%d cached=%d prompt_ms=%d eval=%d eval_ms=%d total_ms=%d load_ms=%d',
      [FLastPromptEvalCount, FLastPromptEvalCachedCount, FLastPromptEvalDuration div 1000000, FLastEvalCount,
      FLastEvalDuration div 1000000, FLastTotalDuration div 1000000, FLastLoadDuration div 1000000]);

    Result := Helper.FullFinal;
  finally
    Helper.Free;
  end;
end;

function TCustomOllamaManager.ChatWithTools(const ModelName, MessagesJson, ToolsJson: string; out AKind: TOllamaErrorKind;
  out AErrorMsg: string): string;
begin
  Result := ChatWithTools(ModelName, MessagesJson, ToolsJson, nil, nil, AKind, AErrorMsg);
end;

function TCustomOllamaManager.ChatWithTools(const ModelName, MessagesJson, ToolsJson: string;
  AOnContent, AOnThinking: TOllamaStreamCallback; out AKind: TOllamaErrorKind; out AErrorMsg: string): string;
begin
  Result := ChatWithTools(ModelName, MessagesJson, ToolsJson, AOnContent, AOnThinking, AKind, AErrorMsg, FThinkMode);
end;

function TCustomOllamaManager.ChatWithTools(const ModelName, MessagesJson, ToolsJson: string;
  AOnContent, AOnThinking: TOllamaStreamCallback; out AKind: TOllamaErrorKind; out AErrorMsg: string;
  AThinkMode: TOllamaThinkMode): string;
var
  JsonBody, ContentStr, ThinkingStr: string;
  Data, MsgData: TJSONData;
  Cancelled: boolean;
begin
  Result := '';
  AKind := oekNone;
  AErrorMsg := '';
  if Trim(MessagesJson) = '' then
  begin
    AKind := oekUnknown;
    AErrorMsg := 'Empty messages';
    Exit;
  end;
  //jcf:format=off
  if ToolsJson <> '' then
    JsonBody := Format('{"model":"%s","messages":%s,"tools":%s,"keep_alive":%d%s%s,"stream":false}',
      [ModelName, MessagesJson, ToolsJson, FKeepAlive, BuildOptionsJson, BuildThinkJson(AThinkMode)])
  else
    JsonBody := Format('{"model":"%s","messages":%s,"keep_alive":%d%s%s,"stream":false}',
      [ModelName, MessagesJson, FKeepAlive, BuildOptionsJson, BuildThinkJson(AThinkMode)]);
  //jcf:format=on
  Result := ApiPost('/api/chat', JsonBody, AKind, AErrorMsg);
  if AKind <> oekNone then
  begin
    DoError(AKind, ModelName, AErrorMsg);
    Result := '';
    Exit;
  end;
  if Trim(Result) = '' then
  begin
    AKind := oekUnknown;
    AErrorMsg := 'Empty response from server';
    DoError(AKind, ModelName, AErrorMsg);
    Exit;
  end;
  // Emit thinking and content as single chunks from the full response
  Data := nil;
  try
    try
      Data := GetJSON(Result);
      if (Data <> nil) and (Data.JSONType = jtObject) then
      begin
        // Extract usage statistics from the top-level response
        FLastPromptEvalCount := TJSONObject(Data).Get('prompt_eval_count', 0);
        FLastEvalCount := TJSONObject(Data).Get('eval_count', 0);
        FLastPromptEvalCachedCount := TJSONObject(Data).Get('prompt_eval_cached_count', int64(-1));
        FLastPromptEvalDuration := TJSONObject(Data).Get('prompt_eval_duration', int64(0));
        FLastEvalDuration := TJSONObject(Data).Get('eval_duration', int64(0));
        FLastTotalDuration := TJSONObject(Data).Get('total_duration', int64(0));
        FLastLoadDuration := TJSONObject(Data).Get('load_duration', int64(0));

        FLastRequestStats := Format('prompt=%d cached=%d prompt_ms=%d eval=%d eval_ms=%d total_ms=%d load_ms=%d',
          [FLastPromptEvalCount, FLastPromptEvalCachedCount, FLastPromptEvalDuration div 1000000,
          FLastEvalCount, FLastEvalDuration div 1000000, FLastTotalDuration div 1000000, FLastLoadDuration div 1000000]);
        MsgData := TJSONObject(Data).Find('message');
        if (MsgData <> nil) and (MsgData.JSONType = jtObject) then
        begin
          ThinkingStr := TJSONObject(MsgData).Get('thinking', '');
          ContentStr := TJSONObject(MsgData).Get('content', '');
          if (ThinkingStr <> '') and Assigned(AOnThinking) then
          begin
            Cancelled := False;
            AOnThinking(ThinkingStr, Cancelled);
          end;
          if (ContentStr <> '') and Assigned(AOnContent) then
          begin
            Cancelled := False;
            AOnContent(ContentStr, Cancelled);
          end;
        end;
      end;
    except
      ; // Ignore parse errors, caller still gets raw response
    end;
  finally
    Data.Free;
  end;
end;

{%EndRegion}

end.
