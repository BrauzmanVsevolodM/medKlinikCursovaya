package ru.course.medklinik.ui.common;

import java.util.function.Consumer;
import ru.course.medklinik.data.remote.ApiError;
import ru.course.medklinik.data.repository.Callback;

public abstract class FormViewModel<T> extends StateViewModel<T> {
    private boolean submitting;
    protected boolean beginSubmit() {
        if (submitting) return false;
        submitting = true;
        return true;
    }
    protected <R> Callback<R> submitted(Consumer<R> success) {
        return new Callback<R>() {
            public void onSuccess(R data) {
                submitting = false;
                success.accept(data);
            }
            public void onError(ApiError error) {
                submitting = false;
                fail(error);
            }
        };
    }
}
