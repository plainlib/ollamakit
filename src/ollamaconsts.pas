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
  rsError = 'error: ';
  rsProjectAppNameNotConfigured = 'application name is not configured';
  rsProjectsHeader = 'Projects:';
  rsProjectPromptUpdated = 'projectprompt updated';
  rsProjectNameEmpty = 'project name cannot be empty';
  rsProjectAlreadyExists = 'project already exists: %s';
  rsProjectSaveFailed = 'failed to save project';
  rsProjectSaveCurrentFailed = 'failed to save current project';
  rsProjectRenameFailed = 'failed to rename project directory';
  rsProjectSaveRenamedFailed = 'failed to save renamed project';
  rsProjectDirectoryCreateFailed = 'failed to create project directory';
  rsProjectSaveNewFailed = 'failed to save new project';
  rsProjectNotFound = 'project not found: %s';
  rsProjectLoadFailed = 'failed to load project: %s';
  rsProjectRemoveUsage = 'usage: remove project <name>';
  rsProjectLoadFallbackFailed = 'failed to load fallback project: %s';
  rsProjectDeleteFailed = 'failed to delete project directory';
  rsProjectCreateDefaultFailed = 'failed to create default project';
  rsProjectDeleted = 'project deleted: %s';
  rsProjectDeletedCurrent = 'project deleted: %s%sproject = %s';
  rsProjectUnknownCommand = 'unknown project command';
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

  { TermManager }
  rsTermDirectoryNotFound = 'Directory not found: %s';
  rsTermAgentNotAttached = 'agent is not attached';
  rsTermRemoveChatUsage = 'usage: remove chat <name>';
  rsTermChatNotFound = 'chat not found: %s';
  rsTermChatDeleted = 'chat deleted: %s';
  rsTermRemoveUsage = 'usage: remove chat <name> | remove project <name>';
  rsTermUnknownBuiltin = 'Unknown builtin: %s';
  rsTermSetUsage = 'usage: set <name> <value>';
  rsTermPropertyHelpHint = 'use "help" for property lists';
  rsTermSetModeUsage = 'usage: set mode talk|task|plan|interview';
  rsTermSetChatUsage = 'usage: set chat <name>';
  rsTermChatSwitchFailed = 'cannot switch chat';
  rsTermSetChatNameUsage = 'usage: set chatname <name>';
  rsTermPlanCleared = 'Plan cleared';
  rsTermPlanIndentError = 'plan indentation must be exactly two spaces for substeps';
  rsTermPlanTabsError = 'tabs are not supported for plan indentation';
  rsTermPlanSubstepParentError = 'a substep must follow a parent step';
  rsTermPlanSubstepLimitError = 'a plan step cannot contain more than 100 substeps';
  rsTermPlanStepLimitError = 'a plan cannot contain more than 100 steps';
  rsTermPlanEmptyError = 'the plan contains no steps';
  rsTermPlanSaveError = 'failed to save the plan';
  rsTermPlanCreated = 'Plan created. Send a message to start execution.';
  rsTermGetUsage = 'usage: get <name>';
  rsTermNoPlan = 'No plan';
  rsTermNoChats = 'No chats';
  rsTermChatsHeader = 'Chats:';
  rsTermNoInstalledSkills = 'No installed skills';
  rsTermNewSkillUsage = 'usage: new skill <name> [text or file]';
  rsTermSkillContentEmpty = 'skill content is empty';
  rsTermSkillYamlHeaderNotClosed = 'YAML header is not closed';
  rsTermSkillCreated = 'skill created: %s';
  rsTermRemoveSkillUsage = 'usage: remove skill <name>';
  rsTermSkillRemoved = 'skill removed: %s';
  rsTermSetSkillUsage = 'usage: set skill <name> from <file>';
  rsTermFileNotFound = 'file not found: %s';
  rsTermSkillUpdated = 'skill updated: %s';
  rsTermSkillCommandUsage = 'usage: skill list|show|new|remove|set|search|fetch';
  rsTermSkillSearchHeader = '## Skill Search';
  rsTermSkillSearchQuery = '> **Query:** %s';
  rsTermSkillSearchFound = '> **Found:** %d';
  rsTermSkillSearchEmpty = '*No skills found.*';
  rsTermSkillSearchId = '- **ID:** `%s`';
  rsTermSkillSearchSource = '- **Source:** `%s`';
  rsTermSkillSearchInstalls = '- **Installs:** %d';
  rsTermDeleteChatConfirm = 'Delete chat "%s"? [y/N]: ';
  rsTermPressEscToCancel = 'Press Esc again to cancel the operation';
  rsTermPressEscToCancelQuestion = 'Press Esc again to cancel the question';
  rsTermPressEscToExit = 'Press Esc again to exit';
  rsTermFetchingModelList = 'Fetching model list from %s ...';
  rsTermFetchingRunningModels = 'Fetching running models from %s ...';
  rsTermFetchingModelInfo = 'Fetching info for %s ...';
  rsTermQueryingServer = 'Querying %s ...';
  rsTermModelListTimeout = 'timeout waiting for model list';
  rsTermRunningModelsTimeout = 'timeout waiting for running models';
  rsTermNoModelsInstalled = '(no models installed)';
  rsTermNoRunningModels = '(no running models)';
  rsTermInstalledModels = 'Installed models (%d):';
  rsTermUnknown = 'unknown';
  rsTermForever = 'Forever';
  rsTermStopping = 'Stopping...';
  rsTermOllamaShowUsage = 'usage: ollama show <model>';
  rsTermOllamaTestUsage = 'usage: ollama test <model>';
  rsTermOllamaPullUsage = 'usage: ollama pull <model>';
  rsTermOllamaRemoveUsage = 'usage: ollama rm <model>';
  rsTermOllamaStopUsage = 'usage: ollama stop <model>';
  rsTermOllamaLoadUsage = 'usage: ollama load <model>';
  rsTermOllamaUnloadUsage = 'usage: ollama unload <model>';
  rsTermOllamaCopyUsage = 'usage: ollama copy <source> <destination>';
  rsTermOllamaCreateUsage = 'usage: ollama create <name> <modelfile-path>';
  rsTermOllamaContextUsage = 'usage: ollama context [tokens], 0 = Ollama default';
  rsTermOllamaContextDefault = 'num_ctx: 0 (Ollama default)';
  rsTermOllamaContextReset = 'context reset to Ollama default';
  rsTermOllamaContextSet = 'context set to %d tokens';
  rsTermOllamaUnknownCommand = 'unknown ollama subcommand: %s';
  rsTermOllamaHelpHint = 'use "ollama help" for the full list';
  rsTermBenchmarkStart = 'Testing model: %s';
  rsTermBenchmarkGenerating = 'Generating benchmark text (512 tokens max)...';
  rsTermBenchmarkInvalidResponse = 'invalid benchmark response';
  rsTermBenchmarkResults = 'Performance results:';
  rsTermBenchmarkLoadDuration = 'Load duration:';
  rsTermBenchmarkPromptTokens = 'Prompt tokens:';
  rsTermBenchmarkPromptEvalTime = 'Prompt eval time:';
  rsTermBenchmarkPromptEvalRate = 'Prompt eval rate:';
  rsTermBenchmarkGeneratedTokens = 'Generated tokens:';
  rsTermBenchmarkGenerationTime = 'Generation time:';
  rsTermBenchmarkGenerationRate = 'Generation rate:';
  rsTermBenchmarkTotalDuration = 'Total duration:';
  rsTermPullingModel = 'Pulling %s from %s ...';
  rsTermPullNoProgress = 'no progress from server for 60 seconds';
  rsTermPullCancelled = 'pull cancelled: %s';
  rsTermPullComplete = 'pull complete: %s';
  rsTermDeletingModel = 'Deleting %s ...';
  rsTermModelDeleted = 'deleted: %s';
  rsTermUnloadingModel = 'Unloading %s ...';
  rsTermModelUnloaded = 'unloaded: %s';
  rsTermLoadingModel = 'Loading %s into memory ...';
  rsTermModelLoaded = 'loaded: %s';
  rsTermCopyingModel = 'Copying %s to %s ...';
  rsTermModelCopied = 'copied: %s -> %s';
  rsTermCreatingModel = 'Creating %s from %s ...';
  rsTermCannotReadFile = 'cannot read %s';
  rsTermModelCreated = 'created: %s';
  rsTermOllamaVersion = 'ollama version: %s';
  rsTermModelsRefreshHint = 'tip: models always refreshes from %s';
  rsTermScriptFileNotFound = 'Script file not found: %s';
  rsTermUnsupportedShellPrefix = 'Shell prefix "%s" is not supported on this platform';
  rsTermModelDisabled = 'Model is disabled. Please check the config.';
  rsTermCancelling = '[cancelling...]';
  rsTermTimeout = '[timeout]';
  rsTermInterrupted = '^C (interrupted)';
  rsTermOutputTruncated = '[output truncated at %d bytes]';
  rsTermNoAgentAttached = 'no agent attached';
  rsTermAgentManagerMissing = 'agent has no OllamaManager';
  rsTermAvailableSkills = 'Available Skills:';
  rsTermBatchInputUnavailable = 'Interactive input is unavailable in batch mode';
  rsTermBatchScriptsUnsupported = 'Windows batch scripts are not supported on this platform: %s';
  rsTermScriptExtensionUnsupported = 'Unsupported script extension: %s';
  rsTermAgentMaxStepsReached = 'Maximum agent steps reached';
  rsTermAgentExecutionFailed = 'Agent execution failed';
  rsTermEmptyResponseFromModel = 'empty response from model';
  rsTermMaxStepsReachedBadge = 'max steps reached';
  rsTermAgentNotConfigured = 'agent not configured: %s';
  rsTermPlanGoal = 'goal: ';
  rsTermToolArguments = 'Arguments:';
  rsTermShellHistoryErrorHint = '(some of the commands above produced error output)';
  rsTermDays = '%d days';
  rsTermHours = '%d hours';
  rsTermMinutes = '%d minutes';
  rsTermSeconds = '%d seconds';

  { AgentTools }
  rsToolTypeDirectory = 'Type: Directory';
  rsToolTypeFile = 'Type: File';
  rsToolSize = 'Size: %s bytes';
  rsToolModified = 'Modified: %s';
  rsToolSearch = 'Search: %s';
  rsToolSkillSearchHeader = 'SKILL SEARCH';
  rsToolQuery = 'Query: %s';
  rsToolFound = 'Found: %d';
  rsToolSkillId = '  ID: %s';
  rsToolSkillSource = '  Source: %s';
  rsToolSkillInstalls = '  Installs: %d';
  rsToolNoSkillsFound = 'No skills found.';
  rsToolInstalledSkill = 'Installed skill: %s';
  rsToolSkill = 'Skill: %s/%s';
  rsToolPreviewLimit = ' [limit %s bytes reached]';

implementation

end.
