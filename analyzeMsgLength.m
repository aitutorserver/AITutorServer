function lengthInstruction = analyzeMsgLength(prompt)
    prompt = lower(string(prompt));
    lengthInstruction = "short";

    if contains(prompt,["short","Short"])
        lengthInstruction = "short";
    elseif contains(prompt,["medium","Medium"])
        lengthInstruction = "medium";
    else 
        lengthInstruction = "long";
    end

end