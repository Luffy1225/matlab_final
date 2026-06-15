function show_results(inputDir, txtFile)
    % Parse the output txt file and visually display the bounding boxes in MATLAB.
    %
    % Usage:
    %   show_results()                 - Uses default paths:
    %                                    Input: 'sample 2026/sample 2026/'
    %                                    TXT file: '411285052.txt'
    %   show_results(inputDir)         - Custom input directory
    %   show_results(inputDir, txtFile)- Custom input directory and text file
    
    if nargin < 1 || isempty(inputDir)
        inputDir = 'sample 2026/sample 2026/';
        if ~exist(inputDir, 'dir')
            inputDir = './';
        end
    end
    
    if nargin < 2 || isempty(txtFile)
        txtFile = '411285052.txt';
    end
    
    if ~exist(txtFile, 'file')
        error('Error: The output file "%s" does not exist. Please run "detect_plate" first.\n', txtFile);
    end
    
    fid = fopen(txtFile, 'r');
    if fid == -1
        error('Error: Could not open output file "%s".\n', txtFile);
    end
    
    fprintf('Reading output results from: %s\n', txtFile);
    fprintf('Loading images from folder: %s\n\n', inputDir);
    
    while ~feof(fid)
        % Read image name (without extension)
        imgName = fgetl(fid);
        if ~ischar(imgName) || isempty(imgName), break; end
        
        % Read detected character count
        charCountLine = fgetl(fid);
        if ~ischar(charCountLine), break; end
        charCount = str2double(charCountLine);
        
        % Read character coordinates
        bboxes = zeros(charCount, 4);
        for i = 1:charCount
            bboxLine = fgetl(fid);
            bboxes(i, :) = sscanf(bboxLine, '%d %d %d %d');
        end
        
        % Attempt to locate image
        imgPath = fullfile(inputDir, [imgName, '.jpg']);
        if ~exist(imgPath, 'file')
            imgPath = fullfile(inputDir, [imgName, '.JPG']);
        end
        
        if exist(imgPath, 'file')
            % Read original image
            img = imread(imgPath);
            
            % Open standard interactive MATLAB figure window
            fig = figure('Name', ['Detected Characters on ', imgName], 'NumberTitle', 'off');
            imshow(img);
            hold on;
            
            % Draw bounding boxes and indexes
            for i = 1:charCount
                x = bboxes(i, 1);
                y = bboxes(i, 2);
                w = bboxes(i, 3);
                h = bboxes(i, 4);
                
                % Draw a red bounding box around the character
                rectangle('Position', [x, y, w, h], 'EdgeColor', 'r', 'LineWidth', 2);
                
                % Add a number index label above the box
                text(x, y - 8, num2str(i), 'Color', 'r', 'FontSize', 12, 'FontWeight', 'bold', 'BackgroundColor', 'w', 'Margin', 1);
            end
            hold off;
            
            title(sprintf('Image: %s.jpg - Detected %d Characters', imgName, charCount), 'FontSize', 14, 'FontWeight', 'bold');
            fprintf('Displayed figure for image: %s (Found %d characters)\n', imgName, charCount);
        else
            fprintf('Warning: Could not find image "%s.jpg" in directory "%s".\n', imgName, inputDir);
        end
    end
    
    fclose(fid);
    fprintf('\nAll active images displayed. You can inspect, zoom, or pan interactively in each MATLAB window.\n');
end
