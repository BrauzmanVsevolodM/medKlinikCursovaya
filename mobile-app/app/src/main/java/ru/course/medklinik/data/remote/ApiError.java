package ru.course.medklinik.data.remote;

public final class ApiError implements java.io.Serializable {
    public final int status;
    public final String message;
    public ApiError(int status, String message) {
        this.status = status;
        this.message = message;
    }
}
