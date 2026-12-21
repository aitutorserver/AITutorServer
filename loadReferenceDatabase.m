function referenceDB = loadReferenceDatabase(contentFolder)
% Load local course materials into memory.
%   Reads all supported files in the content folder and stores the
%   extracted text in memory for fast searching.
%   Supported file types:
%       *.pdf
%       *.docx
%       *.txt
%       *.m
%       *.pptx
%   Output
%       referenceDB(k).Name
%       referenceDB(k).Folder
%       referenceDB(k).FullPath
%       referenceDB(k).Extension
%       referenceDB(k).Text
% Example
%   db = loadReferenceDatabase;
%   disp(db(1).Name)

    if nargin < 1
        contentFolder = "C:\AI Tutor\Content";
    end

    fprintf("\nLoading reference database...\n");

    fileList = [ ...
        dir(fullfile(contentFolder,"**","*.pdf")); ...
        dir(fullfile(contentFolder,"**","*.pptx")); ...
        dir(fullfile(contentFolder,"**","*.docx")); ...
        dir(fullfile(contentFolder,"**","*.txt")); ...
        dir(fullfile(contentFolder,"**","*.m"))];

    referenceDB = struct( ...
        'Name',{}, ...
        'Folder',{}, ...
        'FullPath',{}, ...
        'Extension',{}, ...
        'Text',{});

    count = 0;


    for k = 1:numel(fileList)

        filename = fullfile(fileList(k).folder,fileList(k).name);

        try

            txt = extractFileText(filename);

            txt = string(txt);

            txt = replace(txt,newline," ");

            txt = regexprep(txt,"\s+"," ");

            count = count + 1;
     
            [~, name, ext] = fileparts(fileList(k).name);
            referenceDB(count).Name = name;
            referenceDB(count).Folder = fileList(k).folder;
            referenceDB(count).FullPath = filename;
            referenceDB(count).Extension = ext;
            referenceDB(count).Text = txt;


        catch ME

            fprintf(2,...
                "Skipping %s (%s)\n",...
                fileList(k).name,...
                ME.message);

        end

    end
    fprintf("Loaded %d reference files.\n",numel(referenceDB));
    
end