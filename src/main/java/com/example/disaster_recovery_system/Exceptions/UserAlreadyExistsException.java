package com.example.disaster_recovery_system.Exceptions;

public class UserAlreadyExistsException extends RuntimeException {
    public UserAlreadyExistsException(String email) {
        super("A user with email " + email + " already exists");
    }
}