function referenceFiles = findRelevantContent(query, referenceDB, maxResults)
    if nargin < 3 || isempty(maxResults)
        maxResults = 3;
    end

    referenceFiles = strings(0,1);

    if isempty(referenceDB) || strlength(strtrim(string(query))) == 0
        return
    end

    % Thresholds
    minKeywordLength = 3;    % ignore very short tokens
    minCoverage      = 0.5;  % doc must contain >= 50% of the query keywords
    minScore         = 2.0;  % stops weak, incidental matches
    relativeCutoff   = 0.5;  % keep files scoring >= 50% of the top score
    commonDocFrac    = 0.8;  % words in >80% of docs carry no information

    % Remove common / filler words (incl. greetings and test)

    stopWords = [ ...
        "a","an","the","is","are","was","were","be","been","am", ...
        "of","to","in","on","for","with","at","by","from","as","and","or","but", ...
        "how","what","why","when","where","which","who","whom", ...
        "can","could","would","should","will","shall","may","might","must", ...
        "do","does","did","done","have","has","had", ...
        "i","me","my","mine","you","your","we","our","it","its","this","that", ...
        "these","those","there","here","they","them","their","he","she", ...
        "show","tell","explain","give","get","know","want","need","help", ...
        "please","thanks","thank","thx","ok","okay","yes","yeah","no","nope", ...
        "hello","hi","hey","hiya","howdy","greetings","morning","afternoon","evening", ...
        "test","testing","tests","tested","asdf","qwerty","foo","bar","blah", ...
        "something","anything","about","just","some","any","all","more","much", ...
        "very","really","also","not","then","than","so","if","into","out","up", ...
        "question","questions","answer","example","thing","things","stuff"];

    keywords = tokenize(query);
    keywords = keywords(strlength(keywords) >= minKeywordLength);
    keywords = keywords(~ismember(keywords, stopWords));
    keywords = unique(keywords, "stable");

    if isempty(keywords)
        return   % query was only greetings / filler
    end
    % Count WHOLE WORD matches in each document's text and filename

    nDocs = numel(referenceDB);
    nKw   = numel(keywords);

    tf      = zeros(nDocs, nKw);
    nameHit = false(nDocs, nKw);

    for k = 1:nDocs
        textWords = tokenize(referenceDB(k).Text);
        nameWords = tokenize(referenceDB(k).Name);

        for j = 1:nKw
            tf(k,j)      = sum(textWords == keywords(j));
            nameHit(k,j) = any(nameWords == keywords(j));
        end
    end

    % Weight keywords by rarity (IDF): words found everywhere count little

    present = (tf > 0) | nameHit;
    df  = sum(present, 1);
    idf = log((nDocs + 1) ./ (df + 1)) + 1;

    if nDocs >= 5
        idf(df > commonDocFrac * nDocs) = 0;
    end

    informative = idf > 0;
    if ~any(informative)
        return
    end

    % Score: log-scaled term frequency (so long files don't win by size)
    %  plus a bonus for keywords that appear in the filename

    tfWeight = zeros(size(tf));
    tfWeight(tf > 0) = 1 + log(tf(tf > 0));

    weight = tfWeight + 2 * nameHit;
    scores = weight * idf(:);

    coverage = sum(present(:, informative), 2) / nnz(informative);

    % Keep only genuinely relevant documents

    valid = find(scores >= minScore & coverage >= minCoverage);
    if isempty(valid)
        return
    end

    [sortedScores, order] = sort(scores(valid), "descend");
    idx = valid(order);

    idx = idx(sortedScores >= relativeCutoff * sortedScores(1));
    idx = idx(1:min(maxResults, numel(idx)));

    % Return filenames only
    referenceFiles = strings(numel(idx), 1);
    for k = 1:numel(idx)
        referenceFiles(k) = string(referenceDB(idx(k)).Name);
    end
    referenceFiles = referenceFiles(strlength(strtrim(referenceFiles)) > 0);
end

function words = tokenize(x)
% Lower-case alphanumeric words from char/string/cellstr input.
    if isempty(x)
        words = strings(1,0);
        return
    end
    s = strjoin(cellstr(string(x)), " ");
    words = string(regexp(lower(s), '[a-z0-9]+', 'match'));
    if isempty(words)
        words = strings(1,0);
    end
end

