package ru.course.medklinik.ui.common;

import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;
import androidx.lifecycle.ViewModel;
import ru.course.medklinik.data.remote.ApiError;
import ru.course.medklinik.data.repository.Callback;

public abstract class StateViewModel<T> extends ViewModel {
    protected final MutableLiveData<UiState<T>> state = new MutableLiveData<>();
    protected final MutableLiveData<Event<Action>> events = new MutableLiveData<>();
    private boolean cleared;
    protected boolean forceRefresh;
    private final MutableLiveData<Boolean> refreshing = new MutableLiveData<>(false);
    public LiveData<Boolean> refreshing() { return refreshing; }
    protected void finishRefresh() { refreshing.setValue(false); }
    public void load() { }
    public void refresh() {
        if (Boolean.TRUE.equals(refreshing.getValue())) return;
        forceRefresh = true;
        refreshing.setValue(true);
        load();
    }
    protected void beginLoading() {
        if (state.getValue() == null || state.getValue().status != UiState.Status.SUCCESS) state.setValue(UiState.loading());
    }
    protected void readError(ApiError error) {
        if (error.status == 401) fail(error);
        else if (state.getValue() != null && state.getValue().status == UiState.Status.SUCCESS) emit("refreshError", error);
        else state.setValue(UiState.error(error));
    }
    public LiveData<UiState<T>> state() {
        return state;
    }
    public LiveData<Event<Action>> events() {
        return events;
    }
    protected void emit(String target, java.io.Serializable data) {
        if (!cleared) events.setValue(new Event<>(new Action(target, data)));
    }
    protected <R> Callback<R> callback(java.util.function.Consumer<R> success) {
        return callback(success, this::finishRefresh);
    }
    protected <R> Callback<R> callback(java.util.function.Consumer<R> success, Runnable complete) {
        boolean forced = forceRefresh;
        forceRefresh = false;
        return new Callback<R>() {
            public boolean forceRefresh() { return forced; }
            public void onComplete() { complete.run(); }
            public void onSuccess(R data) {
                if (!cleared) success.accept(data);
            }
            public void onError(ApiError error) {
                if (!cleared) readError(error);
            }
        };
    }
    protected <R> Callback<R> operation(java.util.function.Consumer<R> success) {
        return new Callback<R>() {
            public void onSuccess(R data) {
                if (!cleared) success.accept(data);
            }
            public void onError(ApiError error) {
                if (cleared) return;
                state.setValue(null);
                fail(error);
            }
        };
    }
    protected void fail(ApiError error) {
        emit("error", error);
    }
    protected boolean loading() {
        return state.getValue() != null && state.getValue().status == UiState.Status.LOADING;
    }
    protected void invalid(String message) {
        fail(new ApiError(0, message));
    }
    @Override protected void onCleared() {
        cleared = true;
    }
}
