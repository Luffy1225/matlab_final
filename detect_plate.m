function detect_plate(inputDir, outputFile)
    % Main entry function for the License Plate Character Detection project.
    % 
    % Usage:
    %   detect_plate()                 - Uses default paths:
    %                                    Input: 'sample 2026/sample 2026/'
    %                                    Output: '411285052.txt'
    %   detect_plate(inputDir)         - Specifying custom input directory
    %   detect_plate(inputDir, output) - Specifying custom input and output file
    
    if nargin < 1 || isempty(inputDir)
        % Default input directory containing the test images
        inputDir = 'sample 2026/sample 2026/';
        if ~exist(inputDir, 'dir')
            % Fallback to current directory if default directory doesn't exist
            inputDir = './';
        end
    end
    
    if nargin < 2 || isempty(outputFile)
        % Default output file named with the group leader's student ID
        outputFile = '411285052.txt';
    end
    
    fprintf('========================================================\n');
    fprintf('License Plate Character Detection & Segmentation System\n');
    fprintf('Student ID: 411285052\n');
    fprintf('Input Directory: %s\n', inputDir);
    fprintf('Output Text File: %s\n', outputFile);
    fprintf('========================================================\n\n');
    
    % Find all .jpg files in the directory
    dirPattern = fullfile(inputDir, '*.jpg');
    files = dir(dirPattern);
    
    if isempty(files)
        % Try uppercase just in case of case-sensitive environments
        dirPattern = fullfile(inputDir, '*.JPG');
        files = dir(dirPattern);
    end
    
    if isempty(files)
        error('Error: No JPG images found in the directory "%s".\n', inputDir);
    end
    
    % Sort files alphabetically by name to ensure consistent order
    [~, sortIdx] = sort({files.name});
    files = files(sortIdx);
    
    % Open output file for writing
    fid = fopen(outputFile, 'w');
    if fid == -1
        error('Error: Could not open output file "%s" for writing.\n', outputFile);
    end
    
    totalImages = length(files);
    fprintf('Found %d images to process.\n', totalImages);
    
    for k = 1:totalImages
        imgName = files(k).name;
        imgPath = fullfile(inputDir, imgName);
        
        % Extract filename without extension (e.g., "001.jpg" -> "001")
        [~, nameOnly, ~] = fileparts(imgName);
        
        fprintf('Processing [%d/%d]: %s... ', k, totalImages, imgName);
        
        try
            % Read original image
            img = imread(imgPath);
            [h, w, c] = size(img);
            
            % Convert to grayscale
            if c == 3
                gray = rgb2gray(img);
            elseif c == 4
                % 4-channel LZW images, drop alpha channel
                gray = rgb2gray(img(:,:,1:3));
            else
                gray = img;
            end
            
            % Process image to find character bounding boxes
            bboxes = detectCharactersInImage(gray, h, w);
            
            % Write to output file
            % Format:
            % Image filename (without extension)
            % Number of detected characters
            % x1 y1 width height (one line per character, space separated)
            fprintf(fid, '%s\n', nameOnly);
            fprintf(fid, '%d\n', size(bboxes, 1));
            
            for b = 1:size(bboxes, 1)
                % Coordinates are 1-indexed, round to nearest integer
                x1 = round(bboxes(b, 1));
                y1 = round(bboxes(b, 2));
                width = round(bboxes(b, 3));
                height = round(bboxes(b, 4));
                
                fprintf(fid, '%d %d %d %d\n', x1, y1, width, height);
            end
            
            fprintf('Success! Found %d characters.\n', size(bboxes, 1));
            
        catch ME
            fprintf('FAILED due to error: %s\n', ME.message);
            % Output standard placeholder so execution doesn't crash
            fprintf(fid, '%s\n', nameOnly);
            fprintf(fid, '0\n');
        end
    end
    
    fclose(fid);
    fprintf('\nProcessing complete. Output file written to: %s\n', outputFile);
    fprintf('========================================================\n');
end

function bboxes = detectCharactersInImage(gray, imgH, imgW)
    % Detect license plate character bounding boxes.
    % Returns an Nx4 matrix where each row is [x, y, w, h].
    
    bboxes = [];
    
    % Level 1: Primary Search - Grid search over standard sensitivities
    sensitivities = [0.40, 0.45, 0.50, 0.55];
    [bboxes, score] = searchSensitivities(gray, imgH, imgW, sensitivities, 5, 9);
    
    % Level 2: Secondary Search (Fallback) - Finer sensitivity grid
    if isempty(bboxes)
        fineSensitivities = 0.30:0.02:0.70;
        [bboxes, score] = searchSensitivities(gray, imgH, imgW, fineSensitivities, 5, 9);
    end
    
    % Level 3: Tertiary Search (Fallback) - Relax character count constraint to 4 or 5
    if isempty(bboxes)
        [bboxes, score] = searchSensitivities(gray, imgH, imgW, sensitivities, 4, 9);
    end
    
    % Level 4: Ultimate Fallback - If all grouping fails, select the best candidate region
    if isempty(bboxes)
        bboxes = getUltimateFallbackBBoxes(gray, imgH, imgW);
    end
end

function [bestBBoxes, bestScore] = searchSensitivities(gray, imgH, imgW, sensitivities, minCount, maxCount)
    bestBBoxes = [];
    bestScore = -1e9;
    
    for sens = sensitivities
        % Binarize image (adaptive thresholding)
        bw = imbinarize(gray, 'adaptive', 'Sensitivity', sens);
        bw_inv = ~bw; % Invert so characters are 1 (white)
        
        % Connected Component Analysis
        cc = bwconncomp(bw_inv);
        stats = regionprops(cc, 'BoundingBox', 'Area', 'Centroid', 'Solidity', 'Extent');
        
        % Filter candidates based on typical license plate character dimensions
        candidates = [];
        for i = 1:length(stats)
            bbox = stats(i).BoundingBox;
            area = stats(i).Area;
            solidity = stats(i).Solidity;
            extent = stats(i).Extent;
            
            bw_char = bbox(3);
            bh_char = bbox(4);
            aspectRatio = bh_char / bw_char;
            
            % Filters:
            % Height in [12, 105], Width in [4, 65], Aspect Ratio in [1.0, 5.0]
            % Solidity in [0.15, 0.90], Extent in [0.15, 0.85], Area in [30, 3200]
            if bh_char >= 12 && bh_char <= 105 && ...
               bw_char >= 4 && bw_char <= 65 && ...
               aspectRatio >= 1.0 && aspectRatio <= 5.0 && ...
               solidity >= 0.15 && solidity <= 0.90 && ...
               extent >= 0.15 && extent <= 0.85 && ...
               area >= 30 && area <= 3200
           
                candidates = [candidates; struct('index', i, 'bbox', bbox, 'centroid', stats(i).Centroid, 'height', bh_char, 'width', bw_char, 'area', area)];
            end
        end
        
        % Run horizontal character grouping if we have enough candidates
        if length(candidates) >= minCount
            [group, score] = findCharacterGroup(candidates, imgH, imgW, minCount, maxCount);
            if score > bestScore
                bestScore = score;
                bestBBoxes = group;
            end
        end
    end
end

function [bestBBoxes, bestScore] = findCharacterGroup(candidates, imgH, imgW, minCount, maxCount)
    bestBBoxes = [];
    bestScore = -1e9;
    
    n = length(candidates);
    for i = 1:n
        anchor = candidates(i);
        h_anchor = anchor.height;
        cy_anchor = anchor.centroid(2);
        
        % Group elements aligned with the anchor
        group = [anchor];
        for j = 1:n
            if i == j, continue; end
            candidate = candidates(j);
            
            % Alignment criteria:
            % 1. Vertical center diff < 32% of anchor height
            % 2. Height diff < 38% of anchor height
            % 3. Centroid horizontal diff < 6.0 * anchor height
            yDiff = abs(candidate.centroid(2) - cy_anchor);
            hDiff = abs(candidate.height - h_anchor);
            xDiff = abs(candidate.centroid(1) - anchor.centroid(1));
            
            if yDiff < 0.32 * h_anchor && ...
               hDiff < 0.38 * h_anchor && ...
               xDiff < 6.0 * h_anchor
                group = [group; candidate];
            end
        end
        
        % Sort group left-to-right by X coordinate
        centroids = [group.centroid];
        cx_coords = centroids(1:2:end);
        [~, sortIdx] = sort(cx_coords);
        group = group(sortIdx);
        
        % Filter consecutive spacing to remove horizontal noise outliers
        validGroup = [group(1)];
        for k = 2:length(group)
            prev = validGroup(end);
            curr = group(k);
            
            % Horizontal gap calculation (current left - previous right)
            gap = curr.bbox(1) - (prev.bbox(1) + prev.bbox(3));
            avgH = (prev.height + curr.height) / 2;
            
            % Allow small overlap (gap is negative) and reasonable spacing
            if gap >= -0.5 * avgH && gap <= 1.25 * avgH
                validGroup = [validGroup; curr];
            else
                if length(validGroup) >= minCount
                    break;
                else
                    validGroup = [curr];
                end
            end
        end
        
        gLen = length(validGroup);
        if gLen >= minCount && gLen <= maxCount
            % Compute composite score
            heights = [validGroup.height];
            centroids_valid = [validGroup.centroid];
            y_coords = centroids_valid(2:2:end);
            
            stdH = std(heights);
            stdY = std(y_coords);
            
            gaps = [];
            for k = 1:(gLen - 1)
                prev = validGroup(k);
                curr = validGroup(k+1);
                gap = curr.bbox(1) - (prev.bbox(1) + prev.bbox(3));
                gaps = [gaps, gap];
            end
            stdGap = std(gaps);
            
            avgH = mean(heights);
            normStdH = stdH / avgH;
            normStdY = stdY / avgH;
            normStdGap = stdGap / avgH;
            
            % Length-based base score
            lenScore = 0;
            if gLen == 6 || gLen == 7
                lenScore = 120;
            elseif gLen == 5
                lenScore = 70;
            else
                lenScore = 40;
            end
            
            % Composite score (penalize variations)
            score = lenScore - 60 * normStdH - 120 * normStdY - 15 * normStdGap;
            
            % Penalize groups too close to the vertical edges (rare for gates)
            avgY = mean(y_coords);
            if avgY < 0.08 * imgH || avgY > 0.92 * imgH
                score = score - 150;
            end
            
            if score > bestScore
                bestScore = score;
                
                % Convert bestGroup structure array to [x, y, w, h] matrix
                bestBBoxes = zeros(gLen, 4);
                for idx = 1:gLen
                    bestBBoxes(idx, :) = validGroup(idx).bbox;
                end
            end
        end
    end
end

function bboxes = getUltimateFallbackBBoxes(gray, imgH, imgW)
    % If grouping fails entirely, this selects 6 character-sized components
    % near the middle of the image, sorted horizontally.
    bboxes = [];
    
    % Binarize with default sensitivity
    bw = imbinarize(gray, 'adaptive', 'Sensitivity', 0.45);
    bw_inv = ~bw;
    
    cc = bwconncomp(bw_inv);
    stats = regionprops(cc, 'BoundingBox', 'Area', 'Centroid', 'Solidity', 'Extent');
    
    candidates = [];
    for i = 1:length(stats)
        bbox = stats(i).BoundingBox;
        area = stats(i).Area;
        
        bw_char = bbox(3);
        bh_char = bbox(4);
        aspectRatio = bh_char / bw_char;
        
        % Very loose filters
        if bh_char >= 10 && bh_char <= 120 && ...
           bw_char >= 3 && bw_char <= 80 && ...
           aspectRatio >= 0.8 && aspectRatio <= 6.0 && ...
           area >= 20 && area <= 5000
       
            % Calculate distance from the image center
            distFromCenterY = abs(stats(i).Centroid(2) - imgH / 2);
            candidates = [candidates; struct('bbox', bbox, 'centroid', stats(i).Centroid, 'distY', distFromCenterY)];
        end
    end
    
    if isempty(candidates)
        % Return a default bbox in the center of the image if absolutely nothing matches
        bboxes = [round(imgW/2 - 100), round(imgH/2 - 20), 200, 40];
        return;
    end
    
    % Sort by Y distance to center, pick top 15 candidates
    [~, sortIdx] = sort([candidates.distY]);
    candidates = candidates(sortIdx);
    numToKeep = min(15, length(candidates));
    candidates = candidates(1:numToKeep);
    
    % Sort these horizontally
    centroids = [candidates.centroid];
    cx_coords = centroids(1:2:end);
    [~, sortIdx] = sort(cx_coords);
    candidates = candidates(sortIdx);
    
    % Select up to 6 components
    numToSelect = min(6, length(candidates));
    bboxes = zeros(numToSelect, 4);
    for idx = 1:numToSelect
        bboxes(idx, :) = candidates(idx).bbox;
    end
end
