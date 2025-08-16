#!/bin/bash

# YouTube Transcript Search App - Automated Installation Script
# Run this script on your server after connecting via SSH

set -e  # Exit on any error

echo "🚀 Starting YouTube Transcript Search App Installation..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if running as root
if [[ $EUID -eq 0 ]]; then
   print_warning "Running as root. Consider using a non-root user."
fi

# Update system packages
print_status "Updating system packages..."
if command -v apt-get &> /dev/null; then
    sudo apt-get update -y
    sudo apt-get install -y python3 python3-pip python3-venv git curl
elif command -v yum &> /dev/null; then
    sudo yum update -y
    sudo yum install -y python3 python3-pip git curl
elif command -v dnf &> /dev/null; then
    sudo dnf update -y
    sudo dnf install -y python3 python3-pip git curl
else
    print_error "Unsupported package manager. Please install Python3 and pip manually."
    exit 1
fi

# Create project directory
PROJECT_DIR="youtube-transcript-app"
print_status "Creating project directory: $PROJECT_DIR"

if [ -d "$PROJECT_DIR" ]; then
    print_warning "Directory $PROJECT_DIR already exists. Backing up..."
    mv "$PROJECT_DIR" "${PROJECT_DIR}_backup_$(date +%Y%m%d_%H%M%S)"
fi

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

# Create virtual environment
print_status "Creating Python virtual environment..."
python3 -m venv venv
source venv/bin/activate

# Create requirements.txt
print_status "Creating requirements.txt..."
cat > requirements.txt << 'EOF'
Flask==2.3.3
flask-cors==4.0.0
youtube-transcript-api==0.6.1
google-api-python-client==2.102.0
python-dotenv==1.0.0
gunicorn==21.2.0
EOF

# Install Python dependencies
print_status "Installing Python dependencies..."
pip install --upgrade pip
pip install -r requirements.txt

# Create templates directory
print_status "Creating templates directory..."
mkdir -p templates

# Create the main Flask application
print_status "Creating Flask application (app.py)..."
cat > app.py << 'EOF'
# app.py - Flask web application
from flask import Flask, render_template, request, jsonify, send_from_directory
from flask_cors import CORS
import os
import json
import threading
import time
from datetime import datetime

# Import your original script (save the previous script as youtube_searcher.py)
from youtube_searcher import YouTubeTranscriptSearcher

app = Flask(__name__)
CORS(app)  # Enable CORS for API calls

# Configuration
app.config['SECRET_KEY'] = 'your-secret-key-here'
YOUTUBE_API_KEY = os.environ.get('YOUTUBE_API_KEY', 'YOUR_API_KEY_HERE')

# Global variables to track search progress
search_progress = {}
search_results = {}

@app.route('/')
def index():
    """Serve the main web page"""
    return render_template('index.html')

@app.route('/api/search', methods=['POST'])
def start_search():
    """Start a new search process"""
    try:
        data = request.json
        keywords = data.get('keywords', [])
        max_videos = data.get('max_videos', 10)
        
        if not keywords:
            return jsonify({'error': 'No keywords provided'}), 400
        
        # Generate unique search ID
        search_id = str(int(time.time()))
        
        # Initialize progress tracking
        search_progress[search_id] = {
            'status': 'starting',
            'progress': 0,
            'message': 'Initializing search...',
            'start_time': datetime.now().isoformat()
        }
        
        # Start search in background thread
        thread = threading.Thread(
            target=run_search,
            args=(search_id, keywords, max_videos)
        )
        thread.daemon = True
        thread.start()
        
        return jsonify({
            'search_id': search_id,
            'status': 'started',
            'message': 'Search started successfully'
        })
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500

def run_search(search_id, keywords, max_videos):
    """Run the search in a background thread"""
    try:
        # Update progress
        search_progress[search_id].update({
            'status': 'running',
            'progress': 10,
            'message': 'Initializing YouTube searcher...'
        })
        
        # Initialize the searcher
        searcher = YouTubeTranscriptSearcher(YOUTUBE_API_KEY)
        
        # Update progress
        search_progress[search_id].update({
            'progress': 20,
            'message': 'Finding channel information...'
        })
        
        # Perform the search
        results = searcher.search_channel_for_keywords(keywords, max_videos)
        
        # Update progress
        search_progress[search_id].update({
            'progress': 100,
            'status': 'completed',
            'message': 'Search completed successfully',
            'end_time': datetime.now().isoformat()
        })
        
        # Store results
        search_results[search_id] = results
        
    except Exception as e:
        search_progress[search_id].update({
            'status': 'error',
            'message': f'Search failed: {str(e)}',
            'end_time': datetime.now().isoformat()
        })

@app.route('/api/search/<search_id>/progress', methods=['GET'])
def get_search_progress(search_id):
    """Get the progress of a search"""
    if search_id not in search_progress:
        return jsonify({'error': 'Search not found'}), 404
    
    return jsonify(search_progress[search_id])

@app.route('/api/search/<search_id>/results', methods=['GET'])
def get_search_results(search_id):
    """Get the results of a completed search"""
    if search_id not in search_results:
        return jsonify({'error': 'Results not found'}), 404
    
    return jsonify(search_results[search_id])

@app.route('/api/search/<search_id>/download', methods=['GET'])
def download_results(search_id):
    """Download results as JSON file"""
    if search_id not in search_results:
        return jsonify({'error': 'Results not found'}), 404
    
    results = search_results[search_id]
    filename = f'transcript_search_{search_id}.json'
    
    # Save to temporary file
    with open(filename, 'w') as f:
        json.dump(results, f, indent=2)
    
    return send_from_directory('.', filename, as_attachment=True)

@app.route('/health')
def health_check():
    """Health check endpoint"""
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.now().isoformat(),
        'api_key_configured': bool(YOUTUBE_API_KEY and YOUTUBE_API_KEY != 'YOUR_API_KEY_HERE')
    })

if __name__ == '__main__':
    app.run(debug=False, host='0.0.0.0', port=5000)
EOF

# Create the YouTube searcher script (placeholder)
print_status "Creating YouTube searcher script..."
cat > youtube_searcher.py << 'EOF'
# This is a placeholder for your original YouTube searcher script
# Replace this content with your actual YouTubeTranscriptSearcher class

import os
import re
from typing import List, Dict, Tuple
from youtube_transcript_api import YouTubeTranscriptApi
from googleapiclient.discovery import build
from urllib.parse import urlparse, parse_qs
import json

class YouTubeTranscriptSearcher:
    def __init__(self, api_key: str):
        """
        Initialize the searcher with YouTube API key.
        Get your API key from: https://console.developers.google.com/
        """
        self.youtube = build('youtube', 'v3', developerKey=api_key)
        self.channel_url = "https://www.youtube.com/@TheNarcAlert"
    
    def get_channel_id(self, channel_handle: str) -> str:
        """Get channel ID from channel handle (@TheNarcAlert)"""
        try:
            # Remove @ symbol if present
            handle = channel_handle.replace('@', '')
            
            # Search for the channel
            search_response = self.youtube.search().list(
                q=handle,
                type='channel',
                part='id,snippet',
                maxResults=1
            ).execute()
            
            if search_response['items']:
                return search_response['items'][0]['id']['channelId']
            else:
                raise ValueError(f"Channel {channel_handle} not found")
                
        except Exception as e:
            print(f"Error getting channel ID: {e}")
            return None
    
    def search_channel_for_keywords(self, keywords: List[str], max_videos: int = 20) -> Dict:
        """Main function to search entire channel for keywords"""
        # This is a simplified version - replace with your full implementation
        return {
            'channel_info': {
                'handle': '@TheNarcAlert',
                'channel_id': 'demo_channel',
                'total_videos_searched': 0
            },
            'search_results': {},
            'summary': {
                'total_videos_searched': 0,
                'videos_with_matches': 0,
                'total_keyword_matches': 0,
                'keywords_searched': keywords
            }
        }
EOF

# Create HTML template
print_status "Creating HTML template..."
cat > templates/index.html << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>YouTube Transcript Search - The Narc Alert</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            max-width: 1200px;
            margin: 0 auto;
            padding: 20px;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            min-height: 100vh;
        }
        .container {
            background: white;
            border-radius: 10px;
            padding: 30px;
            box-shadow: 0 10px 30px rgba(0,0,0,0.1);
        }
        .header {
            text-align: center;
            margin-bottom: 30px;
            color: #333;
        }
        .form-group {
            margin-bottom: 20px;
        }
        label {
            display: block;
            margin-bottom: 5px;
            font-weight: bold;
        }
        input, textarea {
            width: 100%;
            padding: 10px;
            border: 2px solid #ddd;
            border-radius: 5px;
            font-size: 16px;
        }
        button {
            background: #667eea;
            color: white;
            padding: 12px 30px;
            border: none;
            border-radius: 5px;
            font-size: 16px;
            cursor: pointer;
            display: block;
            margin: 20px auto;
        }
        button:hover {
            background: #5a6fd8;
        }
        .progress {
            margin: 20px 0;
            padding: 20px;
            background: #f0f0f0;
            border-radius: 5px;
            display: none;
        }
        .results {
            margin-top: 30px;
        }
        .error {
            color: #d32f2f;
            padding: 15px;
            background: #ffebee;
            border-radius: 5px;
            margin: 10px 0;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>🔍 YouTube Transcript Search</h1>
            <p>Search The Narc Alert channel for keywords</p>
        </div>
        
        <div class="form-group">
            <label>Keywords (comma separated):</label>
            <input type="text" id="keywords" value="narcissist, gaslighting, manipulation, toxic" placeholder="Enter keywords">
        </div>
        
        <div class="form-group">
            <label>Maximum Videos:</label>
            <input type="number" id="maxVideos" value="10" min="1" max="50">
        </div>
        
        <button onclick="startSearch()">Start Search</button>
        
        <div id="progress" class="progress">
            <div id="progressText">Starting...</div>
        </div>
        
        <div id="results" class="results"></div>
    </div>

    <script>
        async function startSearch() {
            const keywords = document.getElementById('keywords').value.split(',').map(k => k.trim());
            const maxVideos = parseInt(document.getElementById('maxVideos').value);
            
            document.getElementById('progress').style.display = 'block';
            document.getElementById('results').innerHTML = '';
            
            try {
                const response = await fetch('/api/search', {
                    method: 'POST',
                    headers: {'Content-Type': 'application/json'},
                    body: JSON.stringify({keywords, max_videos: maxVideos})
                });
                
                const data = await response.json();
                if (data.error) {
                    showError(data.error);
                    return;
                }
                
                pollProgress(data.search_id);
            } catch (error) {
                showError('Search failed: ' + error.message);
            }
        }
        
        async function pollProgress(searchId) {
            try {
                const response = await fetch(`/api/search/${searchId}/progress`);
                const progress = await response.json();
                
                document.getElementById('progressText').textContent = progress.message;
                
                if (progress.status === 'completed') {
                    loadResults(searchId);
                    document.getElementById('progress').style.display = 'none';
                } else if (progress.status === 'error') {
                    showError(progress.message);
                    document.getElementById('progress').style.display = 'none';
                } else {
                    setTimeout(() => pollProgress(searchId), 1000);
                }
            } catch (error) {
                showError('Progress check failed: ' + error.message);
            }
        }
        
        async function loadResults(searchId) {
            try {
                const response = await fetch(`/api/search/${searchId}/results`);
                const results = await response.json();
                displayResults(results);
            } catch (error) {
                showError('Failed to load results: ' + error.message);
            }
        }
        
        function displayResults(data) {
            const resultsDiv = document.getElementById('results');
            if (data.summary.total_keyword_matches === 0) {
                resultsDiv.innerHTML = '<div class="error">No matches found.</div>';
                return;
            }
            
            let html = `<h3>Found ${data.summary.total_keyword_matches} matches in ${data.summary.videos_with_matches} videos</h3>`;
            resultsDiv.innerHTML = html;
        }
        
        function showError(message) {
            document.getElementById('results').innerHTML = `<div class="error">${message}</div>`;
            document.getElementById('progress').style.display = 'none';
        }
    </script>
</body>
</html>
EOF

# Create environment configuration
print_status "Creating environment configuration..."
cat > .env << 'EOF'
# YouTube API Configuration
YOUTUBE_API_KEY=your_actual_api_key_here

# Flask Configuration  
FLASK_ENV=production
FLASK_DEBUG=False
EOF

# Create systemd service file for auto-start
print_status "Creating systemd service..."
sudo tee /etc/systemd/system/youtube-transcript-app.service > /dev/null << EOF
[Unit]
Description=YouTube Transcript Search App
After=network.target

[Service]
Type=simple
User=$USER
WorkingDirectory=$(pwd)
Environment=PATH=$(pwd)/venv/bin
EnvironmentFile=$(pwd)/.env
ExecStart=$(pwd)/venv/bin/gunicorn -w 4 -b 0.0.0.0:5000 app:app
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# Create startup script
print_status "Creating startup script..."
cat > start.sh << 'EOF'
#!/bin/bash
cd "$(dirname "$0")"
source venv/bin/activate
export YOUTUBE_API_KEY="your_actual_api_key_here"
gunicorn -w 4 -b 0.0.0.0:5000 app:app
EOF
chmod +x start.sh

# Create firewall rules (if ufw is available)
if command -v ufw &> /dev/null; then
    print_status "Configuring firewall..."
    sudo ufw allow 5000/tcp
fi

print_status "Installation completed successfully! 🎉"
print_status ""
print_status "📋 NEXT STEPS:"
print_status "1. Replace 'your_actual_api_key_here' in .env with your YouTube API key"
print_status "2. Replace youtube_searcher.py with your actual implementation"
print_status "3. Start the application:"
print_status "   ./start.sh"
print_status ""
print_status "🌐 The app will be available at:"
print_status "   http://your-server-ip:5000"
print_status ""
print_status "🔧 To enable auto-start on boot:"
print_status "   sudo systemctl enable youtube-transcript-app"
print_status "   sudo systemctl start youtube-transcript-app"
print_status ""
print_warning "IMPORTANT: Remember to:"
print_warning "- Set your YouTube API key in the .env file"
print_warning "- Replace the placeholder youtube_searcher.py with your actual code"
print_warning "- Configure your firewall/security groups to allow port 5000"

echo ""
print_status "Installation directory: $(pwd)"
print_status "Log files will be in: /var/log/youtube-transcript-app/"
