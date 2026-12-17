package ru.course.medklinik.data.repository;

public interface Callback<T> {
    default boolean forceRefresh() { return false; }
    default void onComplete() { }
    void onSuccess(T data);
    void onError(ru.course.medklinik.data.remote.ApiError error);
}
