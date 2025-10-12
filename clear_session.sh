#!/bin/bash

# NotePadLite Session Cleaner Script
# This script clears all session data to make the app start fresh

set -e  # Exit on any error

echo "🧹 Clearing NotePadLite session data..."

# Define paths
APP_SUPPORT_DIR="$HOME/Library/Containers/kanishka.NotePadLite/Data/Library/Application Support/NotePadLite"
SESSION_FILE="$APP_SUPPORT_DIR/session.json"
USERDEFAULTS_KEY="NotePadLite.session"
BUNDLE_ID="kanishka.NotePadLite"

# Function to check if NotePadLite is running
check_app_running() {
    if pgrep -f "NotePadLite" > /dev/null; then
        echo "⚠️  NotePadLite is currently running!"
        echo "   Please quit the app first to ensure session data is properly cleared."
        echo "   Press Cmd+Q in NotePadLite or use Activity Monitor to quit it."
        exit 1
    fi
}

# Function to remove session file
remove_session_file() {
    if [ -f "$SESSION_FILE" ]; then
        echo "📁 Removing session file: $SESSION_FILE"
        rm -f "$SESSION_FILE"
        echo "   ✅ Session file removed"
    else
        echo "📁 No session file found (already clean)"
    fi
}

# Function to remove legacy UserDefaults
remove_userdefaults() {
    echo "🗂️  Clearing legacy UserDefaults data..."
    if defaults read "$BUNDLE_ID" "$USERDEFAULTS_KEY" 2>/dev/null >/dev/null; then
        defaults delete "$BUNDLE_ID" "$USERDEFAULTS_KEY"
        echo "   ✅ Legacy UserDefaults data removed"
    else
        echo "   📝 No legacy UserDefaults data found"
    fi
}

# Function to check if directory is empty
check_cleanup() {
    if [ -d "$APP_SUPPORT_DIR" ]; then
        local file_count=$(find "$APP_SUPPORT_DIR" -type f | wc -l | tr -d ' ')
        if [ "$file_count" -eq 0 ]; then
            echo "🎉 Session data successfully cleared!"
            echo "   NotePadLite will start fresh on next launch"
        else
            echo "⚠️  Some files remain in $APP_SUPPORT_DIR"
            echo "   You may want to check manually"
        fi
    else
        echo "🎉 Session data successfully cleared!"
        echo "   NotePadLite will start fresh on next launch"
    fi
}

# Main execution
main() {
    echo "Starting NotePadLite session cleanup..."
    echo "======================================"
    
    # Check if app is running
    check_app_running
    
    # Remove session data
    remove_session_file
    remove_userdefaults
    
    # Verify cleanup
    check_cleanup
    
    echo ""
    echo "✨ Done! NotePadLite session has been cleared."
    echo "   Next time you launch the app, it will start like a fresh install."
}

# Show help if requested
if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    echo "NotePadLite Session Cleaner"
    echo "=========================="
    echo ""
    echo "This script clears all session data for NotePadLite, making it start"
    echo "like a fresh installation with no previously opened documents."
    echo ""
    echo "Usage:"
    echo "  ./clear_session.sh          # Clear session data"
    echo "  ./clear_session.sh --help   # Show this help"
    echo ""
    echo "What it does:"
    echo "  - Removes session.json file"
    echo "  - Clears legacy UserDefaults data"
    echo "  - Checks that NotePadLite is not running"
    echo ""
    echo "Safe to run multiple times."
    exit 0
fi

# Run main function
main