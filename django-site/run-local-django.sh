#!/bin/bash

# Interview Challenge - Development Server Runner

# Check local python version
python_version=$(python --version)
echo "Local Python version: $python_version"
if [ "$python_version" != "Python 3.13.8" ]; then
    echo "Local Python version is not 3.13.8, please use Python 3.13.8"
    exit 1
fi

# Navigate to the Django project directory
cd "$(dirname "$0")/interview_challenge" || exit

# Check if virtual environment exists, if not create one
if [ ! -d "venv" ]; then
    echo "Creating virtual environment..."
    python3 -m venv venv
fi

# Activate virtual environment
echo "Activating virtual environment..."
source venv/bin/activate

# Check virtual environment python version
venv_python_version=$(venv/bin/python --version)
echo "Virtual environment Python version: $venv_python_version"

# Install/upgrade dependencies
echo "Installing dependencies..."
pip install -q --upgrade pip
pip install -q -r ../requirements.txt

# Collect static files
echo "Collecting static files..."
python manage.py collectstatic --noinput

# Start the development server
echo "Starting Django development server..."
echo "Access the application at: http://127.0.0.1:8000"

python manage.py runserver
