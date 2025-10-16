FROM python:3.13.8-slim

# Install system dependencies
RUN apt-get update && apt-get install -y \
    && rm -rf /var/lib/apt/lists/*

# Create a non-root user
RUN useradd -m -u 1000 appuser

# Set work directory and ownership
WORKDIR /app
RUN chown appuser:appuser /app

# Switch to non-root user
USER appuser

# Set environment variables
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

# Install Python dependencies as appuser
COPY --chown=appuser:appuser requirements.txt /app/
RUN pip install --user --upgrade pip && \
    pip install --user -r requirements.txt

# Add user site-packages to PATH
ENV PATH="/home/appuser/.local/bin:${PATH}"

# Copy project
COPY --chown=appuser:appuser interview_challenge /app/

# Collect static files
RUN python manage.py collectstatic --noinput

# Expose port
EXPOSE 8000

# Run gunicorn
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "3", "interview_challenge.wsgi:application"]
