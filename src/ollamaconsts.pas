//-----------------------------------------------------------------------------------
//  OllamaKit Package © 2026 by Alexander Tverskoy
//  Licensed under the MIT License
//  You may obtain a copy of the License at https://opensource.org/licenses/MIT
//-----------------------------------------------------------------------------------

unit OllamaConsts;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, OllamaUtils;

const
  TAG_PULL = 1;
  TAG_MODEL = 2;
  TAG_LOADING = 3;
  TAG_SEPARATOR = 4;
  TAG_CONNECTION = 5;
  TAG_SERVER = 6;
  TAG_KEEPALIVE = 7;
  TAG_STOP_ALL = 8;
  TAG_GROUP = 9;
  MONITOR_RETRY_INTERVAL = 15000;
  THINKING_VISIBLE_LINES = 10;

  INTERACTIVE_COMMANDS =
    '|del|erase|rd|rmdir|ssh|ssh.exe|ssh-keygen|ssh-keygen.exe|scp|scp.exe|sftp|sftp.exe|' +
    'ftp|ftp.exe|telnet|telnet.exe|rlogin|rlogin.exe|mosh|plink|putty|vim|vim.exe|vi|nano|nano.exe|emacs|emacs.exe|ne|micro|joe|' +
    'less|less.exe|more|more.exe|man|man.exe|most|bat|top|htop|btop|atop|glances|nmon|watch|' +
    'tmux|screen|mc|ranger|nnn|lf|yazi|python|python.exe|python3|python3.exe|ipython|ipython.exe|' +
    'node|node.exe|deno|bun|irb|pry|ghci|lua|lua.exe|psql|psql.exe|mysql|mysql.exe|sqlite3|mongosh|redis-cli|' +
    'sqlcmd|sqlcmd.exe|gdb|gdb.exe|lldb|fdb|debug|diskpart|diskpart.exe|wsl|wsl.exe|powershell|powershell.exe|pwsh|pwsh.exe|' +
    'cmd|cmd.exe|sudo|su|passwd|doas|login|gpg|openssl|ollama|ollama.exe|choice|pause|';

  GIT_SENSITIVE_PATHSPEC =
    ' -- . ' + '":(exclude,glob)**/.ssh/**" ' + '":(exclude,glob)**/.aws/**" ' + '":(exclude,glob)**/.gnupg/**" ' +
    '":(exclude,glob)**/*.key" ' + '":(exclude,glob)**/*.pfx" ' + '":(exclude,glob)**/*.p12" ' +
    '":(exclude,glob)**/*.pem" ' + '":(exclude,glob)**/.env" ' + '":(exclude,glob)**/.env.*" ' +
    '":(exclude,glob)**/id_rsa" ' + '":(exclude,glob)**/id_ed25519" ' + '":(exclude,glob)**/id_ecdsa" ' + '":(exclude,glob)**/id_dsa"';

  // Stable names for TAgentFeature members, order must match the enum
  FEATURE_NAMES: array[TAgentFeature] of string = (
    'afFileTools', 'afExecCommand', 'afGit', 'afInteractive', 'afFinish', 'afWebTools', 'afPlanning', 'afSkills'
    );

resourcestring

  { OllamaManager }
  rsPullModelMenu = 'Pull Model...';
  rsStopAllMenu = 'Stop All';
  rsServerMenu = 'Server...';
  rsStartMenu = 'Start';
  rsStopMenu = 'Stop';
  rsCloneMenu = 'Clone...';
  rsCloneParametersCaption = 'Model Parameters';
  rsDeleteMenu = 'Delete';
  rsMoveToGroupMenu = 'Move to group...';
  rsMoveToGroupCaption = 'Model group';
  rsMoveToGroupPrompt = 'Select or enter a group:';
  rsNoGroup = '(No group)';
  rsAddToFavoritesMenu = 'Add to favorites';
  rsRemoveFromFavoritesMenu = 'Remove from favorites';
  rsCopyNameMenu = 'Copy Name';
  rsRenameAliasMenu = 'Rename Alias...';
  rsRenameAliasCaption = 'Model Alias';
  rsRenameAliasPrompt = 'Enter an alias (leave empty to remove it):';
  rsUpdateMenu = 'Update';
  rsTestMenu = 'Benchmark';
  rsTestingPercent = 'Benchmarking... %d%%';
  rsInfoMenu = 'Info...';
  rsLoadingModel = '%s (loading)';
  rsLoadingModelPercent = '%s (loading) %d%%';
  rsLoadingPercent = 'Loading... %d%%';
  rsCancelPullMenu = 'Cancel';
  rsStartingPercent = 'Starting... %d%%';
  rsDeleteConfirm = 'Delete model "%s"?';
  rsPullCaption = 'Pull Ollama model';
  rsPullPrompt = 'Model Name (e.g. llama3.2):';
  rsServerCaption = 'Ollama Server';
  rsServerPrompt = 'Server URL (e.g. http://localhost:11434):';
  rsInfoModelName = 'Model Name';
  rsInfoMetadataError = 'Error fetching metadata: %s';
  rsInfoRunningHeader = 'Running';
  rsInfoModelParameters = 'Model Parameters';
  rsInfoStatusLoaded = 'loaded';
  rsInfoStatusNotLoaded = 'not loaded';
  rsInfoFormat = 'Format: %s';
  rsInfoFamily = 'Family: %s';
  rsInfoParameters = 'Parameters: %s';
  rsInfoQuantization = 'Quantization: %s';
  rsInfoCapabilities = 'Capabilities: %s';
  rsInfoThinkingModesUnknown = 'Thinking modes: not specified';
  rsInfoThinkingUnsupported = 'Thinking: not supported';
  rsInfoModified = 'Modified: %s';
  rsInfoTotalMemory = 'Total memory: %s';
  rsInfoVram = 'VRAM: %s (%d%% GPU)';
  rsInfoContextLength = 'Context length: %d';
  rsInfoUnloadsAt = 'Unloads at: %s';
  rsInfoStatus = 'Status: %s';
  rsInfoCloudModel = '(cloud model)';
  rsHttpError = 'HTTP %d: %s';
  rsConnectionError = 'Connection error';
  rsConnectingStatus = 'Connecting...';
  rsDisconnectedStatus = 'Server unavailable (click to retry)';
  rsConnectMenu = 'Connect';
  rsDisconnectMenu = 'Disconnect';
  rsInfoModelSize = 'Model size: %s';
  rsKeepAliveMenu = 'Keep Alive';
  rsKeepAliveForever = 'Forever';
  rsKeepAlive1Hour = '1 hour';
  rsKeepAlive2Hours = '2 hours';
  rsKeepAlive3Hours = '3 hours';
  rsTestResultsCaption = 'Performance results';
  rsTestLoadDuration = 'Load duration';
  rsTestPromptTokens = 'Prompt tokens';
  rsTestPromptEvalTime = 'Prompt eval time';
  rsTestPromptEvalRate = 'Prompt eval rate';
  rsTestGeneratedTokens = 'Generated tokens';
  rsTestGenerationTime = 'Generation time';
  rsTestGenerationRate = 'Generation rate';
  rsTestTotalDuration = 'Total duration';
  rsStar = '★ ';
  rsInvalidBenchmarkResponse = 'Invalid benchmark response';
  rsInvalidModelListResponse = 'Invalid model list response from Ollama';
  rsSocketError = 'Socket error %d: %s';
  rsEmptyErrorResponse = 'Empty error response from server';
  rsEmptyMessages = 'Empty messages';
  rsStreamingRequestFailed = 'Streaming request failed';
  rsCancelled = 'Cancelled';
  rsCancelledByUser = 'Cancelled by user';
  rsPullInterrupted = 'Pull interrupted before completion';
  rsEmptyServerResponse = 'Empty response from server';
  rsInfoThinkingModes = 'Thinking modes: %s';
  rsInfoThinkingDefault = 'Thinking default: %s';

  { OllamaAgent }
  rsProjectAppNameNotConfigured = 'error: application name is not configured';
  rsProjectsHeader = 'Projects:';
  rsProjectPromptUpdated = 'projectprompt updated';
  rsProjectNameEmpty = 'error: project name cannot be empty';
  rsProjectAlreadyExists = 'error: project already exists: %s';
  rsProjectSaveFailed = 'error: failed to save project';
  rsProjectSaveCurrentFailed = 'error: failed to save current project';
  rsProjectRenameFailed = 'error: failed to rename project directory';
  rsProjectSaveRenamedFailed = 'error: failed to save renamed project';
  rsProjectDirectoryCreateFailed = 'error: failed to create project directory';
  rsProjectSaveNewFailed = 'error: failed to save new project';
  rsProjectNotFound = 'error: project not found: %s';
  rsProjectLoadFailed = 'error: failed to load project: %s';
  rsProjectRemoveUsage = 'usage: remove project <name>';
  rsProjectLoadFallbackFailed = 'error: failed to load fallback project: %s';
  rsProjectDeleteFailed = 'error: failed to delete project directory';
  rsProjectCreateDefaultFailed = 'error: failed to create default project';
  rsProjectDeleted = 'project deleted: %s';
  rsProjectDeletedCurrent = 'project deleted: %s%sproject = %s';
  rsProjectUnknownCommand = 'error: unknown project command';
  rsModelNoToolSupport = 'Model "%s" does not support tool calling. Switch to a tool-capable model or run "set tools none".';
  rsModelUnavailable = 'Model "%s" is not available on the server. Run "models" to list installed models, or "ollama pull %s" to download it.';
  rsModelNoToolSupportCaps =
    'Model "%s" does not support tool calling (capabilities: %s). Switch to a tool-capable model or run "set tools none".';
  rsCommandNoOutput = 'Command produced no output (exit code 1)';
  rsCommandNoOutputExitCode = '(command produced no output, exit code %d)';
  rsCommandExitCode = 'Exit code: %d';
  rsAgentManagerNotAssigned = 'OllamaManager is not assigned';
  rsAgentModelNameEmpty = 'ModelName is empty';
  rsAgentMaxPlanRequests = 'Maximum planning requests reached (%d)';
  rsAgentChatRejected = 'Chat rejected by host';
  rsAgentLLMError = 'LLM error';
  rsAgentContextLengthHint = 'hint: use "cls" to clear history, or "set numctx <larger>" to raise the window';
  rsAgentInvalidLLMJson = 'Invalid JSON from LLM (final=%d, content=%d, thinking=%d)';
  rsAgentEmptyResponseRetries = 'The model returned an empty response after multiple retries';
  rsAgentInterviewAskRetries = 'The model did not submit the interview question through ask_user after multiple attempts';
  rsAgentPlanCompletionRetries = 'Plan step was not explicitly completed after multiple attempts';

implementation

end.
