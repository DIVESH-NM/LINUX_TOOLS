#!/usr/bin/env bash

# ----------------------------------
# UserForge - User Management Tool
# ----------------------------------

# Check administrator permission
if [[ $EUID -ne 0 ]]; then
    echo "Please run this script using sudo."
    exit 1
fi

# Get department group name
read -r -p "Enter department group name: " group_name

# Validate group name
if [[ ! $group_name =~ ^[a-z][a-z0-9_-]*$ ]]; then
    echo "Invalid group name."
    exit 1
fi

# Check whether group already exists
if getent group "$group_name" > /dev/null; then
    echo "Group already exists: $group_name"
else
    if groupadd "$group_name"; then
        echo "Successfully created group: $group_name"
    else
        echo "Failed to create group: $group_name"
        exit 1
    fi
fi

# Get username prefix
read -r -p "Enter username prefix: " prefix

# Validate username prefix
if [[ ! $prefix =~ ^[a-z][a-z0-9_-]*$ ]]; then
    echo "Invalid username prefix."
    exit 1
fi

# Set secure default permissions
umask 077

# Credentials storage location
CREDENTIAL_FILE="/root/userforge_credentials.txt"

# Create credentials file
if ! touch "$CREDENTIAL_FILE"; then
    echo "Failed to create credentials file."
    exit 1
fi

# Ensure credentials file is a regular file, not a symbolic link
if [[ ! -f "$CREDENTIAL_FILE" || -L "$CREDENTIAL_FILE" ]]; then
    echo "Invalid credentials file."
    exit 1
fi

# Set root ownership
if ! chown root:root "$CREDENTIAL_FILE"; then
    echo "Failed to set credentials file ownership."
    exit 1
fi

# Restrict file permissions
if ! chmod 600 "$CREDENTIAL_FILE"; then
    echo "Failed to secure credentials file."
    exit 1
fi

# Initialize counters
success_count=0
skipped_count=0
failed_count=0

# Create 10 users
for i in {1..10}; do

    # Generate username
    username=$(printf "%s%02d" "$prefix" "$i")

    # Check whether user already exists
    if id "$username" > /dev/null 2>&1; then
        echo "Skipping existing user: $username"
        ((skipped_count += 1))
        continue
    fi

    # Create user
    if ! useradd --create-home --shell /bin/bash \
        --gid "$group_name" "$username"; then

        echo "Failed to create user: $username"
        ((failed_count += 1))
        continue
    fi

    # Generate unique random password
    if ! password=$(openssl rand -hex 16) || [[ -z $password ]]; then

        echo "Password generation failed: $username"
        passwd -l "$username"
        unset password
        ((failed_count += 1))
        continue
    fi

    # Assign password
    if ! printf '%s:%s\n' "$username" "$password" | chpasswd; then

        echo "Password assignment failed: $username"
        passwd -l "$username"
        unset password
        ((failed_count += 1))
        continue
    fi

    # Configure password ageing
    if ! chage -d 0 -m 0 -M 90 -W 7 "$username"; then

        echo "Password ageing configuration failed: $username"
        passwd -l "$username"
        unset password
        ((failed_count += 1))
        continue
    fi

    # Store credentials securely
    if ! printf '%s:%s\n' "$username" "$password" >> "$CREDENTIAL_FILE"; then

        echo "Credential storage failed: $username"
        passwd -l "$username"
        unset password
        ((failed_count += 1))
        continue
    fi

    # Report successful creation
    echo "Successfully created and configured: $username"

    ((success_count += 1))

    # Clear password variable
    unset password

done

# ----------------------------------
# Final Summary
# ----------------------------------

echo
echo "================================"
echo "       UserForge Summary"
echo "================================"

echo "Department : $group_name"
echo "Prefix     : $prefix"
echo "Successful : $success_count"
echo "Skipped    : $skipped_count"
echo "Failed     : $failed_count"

echo "================================"
