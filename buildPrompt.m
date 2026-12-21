function promptText = buildPrompt(systemPrompt, chatContext)
% Build the prompt: system text plus conversation history.
lines = "SYSTEM:" + newline + string(systemPrompt);

for k = 1:numel(chatContext)
    msg = chatContext{k};
    lines(end+1) = upper(string(msg.role)) + ":" + newline + string(msg.content); 
end

promptText = strjoin(lines, [newline  newline]);
end