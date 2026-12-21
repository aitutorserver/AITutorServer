function multiClientServer()
    % This program helps students (clients) chat with an AI Tutor through MATLAB.
    % The AI Tutor is connected through MATLAB LLMs and responses are organized for every user.
    % The architecture is built around TCP/IP networking and OpenAI's GPT language models.
    % Main Server Port: Listens for connections from new clients. Each client is assigned a unique, 
    % temporary TCP port for session privacy and traffic isolation.
    % User Authentication: Client usernames (codes) are validated against a local spreadsheet to control access.
    % Session Management: Per-client chat history and connection status are tracked 
    % using in-memory maps for heartbeats, current session context, and open TCP connections.
    % Heartbeat Monitoring: A timer periodically checks whether clients are still active and 
    % cleans up state for those who disconnect or time out.
    % AI Integration: Each client's prompt is routed to an OpenAI GPT model (via MATLAB LLM add-on) 
    % Logging: All messages, prompts, and AI replies are timestamped and saved to log files per client
    % Data Flow
    % Client connects: To the main server port, gets redirected to a dedicated port.
    % Client authenticates: By sending a username; if valid, conversation can continue.
    %     Client sends prompt: Message is stored in a session context and
    %     sent to the AI model.
    %     AI response: GPT generates a reply, which is returned to the client and logged.
    %     Connection health: Heartbeats and timers ensure stale or failed connections are cleaned up automatically.
    % KNOWN ISSUES
    % username with just numbers in the users.xls file causes error
    % usernames with letters and numbers works.
    % LaTeX equations are not processed correctly.

    % Initialize the GPT model by calling the UDF 

    model = initializeModel();
    
    % SERVER & STATE SETUP
    loadenv('address.env');
    address = getenv('ipAddress');

    % This UDF is called to load all content files from a given directory
    referenceDB = loadReferenceDatabase();
    % Read the environment variable to get the first connecting port
    loadenv('portFirst.env');
    % Main port where all clients knock/connect first
    mainPort =  str2double(getenv('portFirst'));
     
    % 19 ports were dedicated to the use of AI Tutor on our server machine.
    % This can be changed based on the ports available
    nextClientPort = mainPort+1;
    totalPortsAvailable = 18;
    nextClientPortVec = nextClientPort:nextClientPort+totalPortsAvailable;
    
    
    portUsage = false(size(nextClientPortVec)); % Each element is false (free) at server start

    % Read users from the spreadsheet. All user names are code words given
    % to each student. Codes known only to faculty not involved in
    % research.
    % All the users with codes are loaded from the spreadsheet
    userMap = loadUsers();
    % These are special tables to help keep track of each client's session and connection.
    % Each client gets its own small server
    clientServers = containers.Map('KeyType', 'char', 'ValueType', 'any'); 
    
    % Tracks when each client last talked
    clientHeartbeats = containers.Map('KeyType', 'char', 'ValueType', 'double'); 
    
    % Saves client chat history/context
    sessionContextMap = containers.Map('KeyType', 'char', 'ValueType', 'any') ;
 
   
     % Create tcp server object
     mainServer = tcpserver(address, mainPort);
     
     % When a client connects/disconnects run this function.
     mainServer.ConnectionChangedFcn = @onMainConnect; 
     
     fprintf('[%s] Main server listening on port %d\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), mainPort);
    
    % Timer checks every 30 seconds to see if anyone has dropped out
    heartbeatTimer = timer('ExecutionMode', 'fixedRate', 'Period', 30, 'TimerFcn', @checkHeartbeats);
    start(heartbeatTimer);

    % The server runs forever; keeps accepting new clients
    while true
        pause(1); % Wait for one second, then check again. Keeps server on.
    end

    
    
    function appendUserLog(username, prompt, response) 
        % UDF to append messages to an existing user log
        logsDir= fullfile("C:\AI Tutor\",'logs');
        if ~isfolder(logsDir)
            mkdir(logsDir);
        end
        % Use a separate file for each username
        userLogFile = fullfile(logsDir, sprintf('%s_session_log.txt', username));
        %fprintf('Appending log to file: %s\n', userLogFile);
    
        fid = fopen(userLogFile, 'a');
        if fid > 0
            ts = datestr(now, 'yyyy-mm-dd HH:MM:SS');
            fprintf(fid, '[%s] User: %s\nPrompt: %s\nResponse: %s\n\n', ts, username, prompt, response);
            fclose(fid);
        else
            warning('Failed to open user session log file for appending.');
        end
    end


    function onMainConnect(server, ~)
        % UDF to check connection and assign client
        % This function runs whenever someone connects or disconnects; sets up first contact.
        if server.Connected
            clientID = sprintf('%s_%d', server.ClientAddress, server.ClientPort);
            fprintf('[%s] Client connected on main port: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID);
            configureTerminator(server, "LF"); % Tell server how messages end.
            configureCallback(server, "terminator", @onMainData); % Set up callback for messages.
        else
            fprintf('[%s] Client disconnected from main port.\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
            configureCallback(server, "off");
        end
    end
    
    function onMainData(server, ~)
        % All the server work happens in this UDF
        % This function is triggered when the server gets data/message.
        try
            data = readline(server); % Read data from client.
            if isempty(data), return; end
            
            clientID = sprintf('%s_%d', server.ClientAddress, server.ClientPort); % Identify who sent it.
            fprintf('[%s] Initial data from %s: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID, data);
            freeIdx = find(~portUsage, 1); % first free port
            if isempty(freeIdx)
                % All ports busy: politely notify client to retry
                busyMsg = jsonencode(struct('status', 'busy', 'message', 'All ports in use, please retry in a few seconds.'));
                writeline(server, busyMsg);
                configureCallback(server, "off"); % Optionally disable further data from this client
                return;
            end
             % Use current port from vector
        assignedPort = nextClientPortVec(freeIdx);
         portUsage(freeIdx) = true;

   
            % Create server object
            dedicatedServer = tcpserver(address, assignedPort, ...
                "ConnectionChangedFcn", @(s,e) onClientConnect(s,e,clientID)); % Make a personal point of entry for this client.
            clientServers(clientID) = dedicatedServer;
            clientHeartbeats(clientID) = now;

            msg = jsonencode(struct('redirectPort', assignedPort)); % Tell the client the new personal port assigneed to it.
          
            fprintf('Sending handshake JSON: [%s]\n', msg);
            writeline(server, msg);
            
            pause(0.05);
            fprintf('[%s] Redirected client %s to port %d\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID, assignedPort);
            configureCallback(server, "off");
        catch ME
            fprintf('[%s] Error in onMainData: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), ME.message);
        end
    end

    function onClientConnect(srv, ~, clientID)
        % UDF Client connection to server port
        % This function handles a client connecting to their personal port; sets up message handling.
        if srv.Connected
            fprintf('[%s] Client %s connected on port %d\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID, srv.LocalPort);
            configureTerminator(srv, "LF");
            configureCallback(srv, "terminator", @(s,e) onClientData(s,e,clientID));
            clientHeartbeats(clientID) = now; % Time of last activity.
        else
            fprintf('[%s] Client %s disconnected from port %d\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID, srv.LocalPort);
            configureCallback(srv, "off");
            cleanupClient(clientID); % Clean up this client.
        end
    end

    
    function onClientData(srv, ~, clientID)
    % UDF where managing/processing messages between user and AI model.
   
    try
        data = readline(srv); % Get user's message.
        if isempty(data), return; end
        clientHeartbeats(clientID) = now; % Mark last activity.
        request = jsondecode(data); % Convert message from JSON.
        username = getField(request, 'username', '');
        prompt = getField(request, 'prompt', '');
       

        % Check if user wants to start over
        resetFlag = false;
        if isfield(request, 'reset')
            resetFlag = logical(request.reset);
        end
        
        % Verify user.
        if isempty(username)
            writeline(srv, jsonencode(struct('error', 'Username is required.')));
            return;
        end
        if ~isKey(userMap, username)
            writeline(srv, jsonencode(struct('error', 'User not registered.')));
            return;
        end

        % Manage separate conversation history for every user on every computer
        ipOnly = string(strtok(clientID, '_'));
        sessionKey = username + "_" + ipOnly
         
        % If user wants to clear chat history
        if resetFlag
            if isKey(sessionContextMap, sessionKey)
                remove(sessionContextMap, sessionKey);
            end
            writeline(srv, jsonencode(struct('response', 'Conversation context reset.')));
            return;
        end
       
        % Gather previous chat messages to help AI remember context
        if isKey(sessionContextMap, sessionKey)
            chatContext = sessionContextMap(sessionKey);
        else
            chatContext = {};
        end
            
        % A new prompt is required for every request
        if isempty(prompt) || isempty(strtrim(prompt))
        
        responseJSON = jsonencode(struct( ...
        'error', 'Please enter a question or MATLAB prompt.'));
        writeline(srv, responseJSON);
        
        return;
        end
        % Add the prompt to the conversation history
        chatContext{end+1} = struct( ...
        'role', 'user', ...
        'content', prompt);
       
       
 
        % Use the client's choice if sent, otherwise guess from the prompt
        if isfield(request, 'detailLevel')
            msgLength = lower(string(request.detailLevel));
        else
            msgLength = analyzeMsgLength(prompt);
        end
          
        % Build the prompt that needs to be sent to the AI Model
        % providing rules and guardrails
        systemPrompt = buildSystemPrompt(msgLength);
        promptText   = buildPrompt(systemPrompt, chatContext);
        % Generate response
        fprintf('History messages: %d\n', numel(chatContext));
        [responseText, ~, httpResponse] = ...
            generate(model, promptText);
        
        body = httpResponse.Body.Data;
        
        if ischar(body) || isstring(body)
            apiResponse = jsondecode(body);
        else
            apiResponse = body;
        end
        
        % This section lets admin know the token usage
        inputTokens = 0; outputTokens = 0; totalTokens = 0;
        if isfield(apiResponse, "usage")
            inputTokens  = apiResponse.usage.prompt_tokens;
            outputTokens = apiResponse.usage.completion_tokens;
            totalTokens  = apiResponse.usage.total_tokens;
        
            fprintf("Model : %s\n", model.ModelName);
            fprintf("Input tokens: %d\n", inputTokens);
            fprintf("Output tokens: %d\n", outputTokens);
            fprintf("Total tokens: %d\n", totalTokens);
        end
        
        logEntry = struct( ...
            'timestamp', char(datetime("now")), ...
            'model', string(model.ModelName), ...
            'inputTokens', inputTokens, ...
            'outputTokens', outputTokens, ...
            'totalTokens', totalTokens);
        
        logFile = fullfile(pwd, "token_usage.jsonl");
        fileID = fopen(logFile, "a");
        if fileID > 0
            fprintf(fileID, '%s\n', jsonencode(logEntry));
            fclose(fileID);
        end
        
        responseText = string(responseText);
        disp("RAW reply: " + responseText);
        
        tok = regexp(responseText, "\[\[\s*UNDERSTOOD\s*:?\s*(.*?)\s*\]\]", 'tokens', 'once');
        studentGotIt = ~isempty(tok);
        cleanText = strtrim(regexprep(responseText, "\[\[\s*UNDERSTOOD.*?\]\]", ""));
        
        if studentGotIt && strlength(cleanText) == 0
            cleanText = "Great work. Here are some course files to review this topic.";
        end
        
        % Save the history (without the marker), or clear it when the topic is closed
        chatContext{end+1} = struct('role','assistant','content',cleanText);
        if studentGotIt
            if isKey(sessionContextMap, char(sessionKey))
                remove(sessionContextMap, char(sessionKey));
            end
        else
            sessionContextMap(char(sessionKey)) = chatContext;
        end
        
        % Look up files only at the end of the topic
        responseForClient = cleanText;
        if studentGotIt
            topicQuery = string(tok{1});
            if strlength(strtrim(topicQuery)) == 0
                topicQuery = cleanText;
            end
            referenceFiles = findRelevantContent(topicQuery, referenceDB, 3);
        
            recommendedFiles = cellstr(string(referenceFiles(:)));
            recommendedFiles = recommendedFiles(strlength(strtrim(string(recommendedFiles))) > 0);
        
            if ~isempty(recommendedFiles)
                responseForClient = cleanText + newline + newline + ...
                    "Recommended chapters from textbook and lectures:" + newline + strjoin(string(recommendedFiles), newline);
            end
        end
        
        clientResponse = struct('response', responseForClient);
        responseJSON = jsonencode(clientResponse);
        writeline(srv, responseJSON);
        
        appendUserLog(username, prompt, cleanChatGPTResponse(cleanText));
              
        
        catch ME
            try
                writeline(srv, jsonencode(struct('error', ME.message)));
            catch
            end
            fprintf('[%s] Error processing client %s: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID, ME.message);
        end
end



function checkHeartbeats(~, ~)
    % This helper function checks every client to see if they're still online
    % And cleans up if they drop out.
    nowTime = now;
    timeoutMinutes = 2;
    keys = clientHeartbeats.keys;
    for k = 1:numel(keys)
        clientID = keys{k};
        lastBeat = clientHeartbeats(clientID);
        elapsed = (nowTime - lastBeat) * 24 * 60;
        if elapsed > timeoutMinutes
            fprintf('[%s] Client %s timed out.\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), clientID);
            cleanupClient(clientID);
            keysToRemove = sessionContextMap.keys;
            for i = 1:numel(keysToRemove)
                if endsWith(keysToRemove{i}, "_" + strtok(clientID, '_'))
                    remove(sessionContextMap, keysToRemove{i});
                end
            end
        end
    end
end

function cleanupClient(clientID)
    % Clean up and remove all server data related to a client who left or was inactive.
    if isKey(clientServers, clientID)
        try
            srv = clientServers(clientID);
            assignedPort = srv.LocalPort;
            % Find the index of this port in nextClientPortVec
            portIdx = find(nextClientPortVec == assignedPort, 1);
            if ~isempty(portIdx)
                portUsage(portIdx) = false; % Mark port as free
            end
            if isvalid(srv)
                delete(srv);
            end
        catch
        end
        remove(clientServers, clientID);
    end
    if isKey(clientHeartbeats, clientID)
        remove(clientHeartbeats, clientID);
    end
end

function val = getField(s, fieldName, defaultVal)
    % This function helps get a named piece of data safely from a user's message.
    if isstruct(s) && isfield(s, fieldName)
        val = char(s.(fieldName));
    else
        val = defaultVal;
    end
end

function text = cleanChatGPTResponse(text)

        text = char(text);
        badCharacter = char(255);
    
        % Fix possessives such as MATLABÿs
        text = strrep( ...
            text, ...
            [badCharacter 's'], ...
            ['''' 's']);
    
        % Fix word connections such as RungeÿKutta
        text = regexprep( ...
            text, ...
            [badCharacter '([A-Za-z])'], ...
            '-$1');

    end
end

 