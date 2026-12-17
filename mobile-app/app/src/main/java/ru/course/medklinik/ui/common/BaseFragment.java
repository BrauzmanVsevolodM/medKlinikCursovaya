package ru.course.medklinik.ui.common;

import android.app.AlertDialog;
import android.os.Bundle;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ArrayAdapter;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.Spinner;
import android.widget.EditText;
import androidx.lifecycle.LiveData;
import androidx.lifecycle.ViewModel;
import androidx.lifecycle.ViewModelProvider;
import java.util.ArrayList;
import java.util.List;
import java.util.function.Consumer;
import java.util.function.Function;
import ru.course.medklinik.R;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.ui.auth.LoginFragment;
import ru.course.medklinik.ui.booking.BookingViewModel;
import ru.course.medklinik.ui.booking.ConfirmFragment;
import ru.course.medklinik.ui.booking.TicketFragment;
import ru.course.medklinik.ui.booking.TimeFragment;
import ru.course.medklinik.ui.doctor.FinishVisitFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public abstract class BaseFragment extends UiKit {
    protected abstract void render();
    @Override public View onCreateView(LayoutInflater inflater, ViewGroup container, Bundle state) {
        host = new FrameLayout(requireContext());
        return host;
    }
    @Override public void onViewCreated(View view, Bundle state) {
        account = app().session.account();
        activeRole = app().session.activeRole() == null ? "" : app().session.activeRole().name();
        if (!app().session.isLoggedIn() && !(this instanceof LoginFragment)) {
            navigator().openRoot(new LoginFragment());
            return;
        }
        render();
    }
    @Override public void onDestroyView() {
        super.onDestroyView();
        host = null;
        root = null;
        body = null;
        bar = null;
        scroll = null;
        swipe = null;
    }
    protected <T extends ViewModel> T vm(Class<T> type) {
        return new ViewModelProvider(this, app().factory).get(type);
    }
    protected <T extends ViewModel> T shared(Class<T> type) {
        return new ViewModelProvider(requireActivity(), app().factory).get(type);
    }
    protected boolean hasBack() {
        return getParentFragmentManager().getBackStackEntryCount() > 0;
    }
    protected void error(ru.course.medklinik.data.remote.ApiError error) {
        if (error.status == 401 && !(this instanceof LoginFragment && !app().session.isLoggedIn())) {
            app().session.clear();
            navigator().openRoot(new LoginFragment());
            return;
        }
        if (validation(error)) return;
        new AlertDialog.Builder(requireContext()).setTitle("Моя медицина").setMessage(error.message).setPositiveButton("Понятно", null).show();
    }
    protected boolean validation(ru.course.medklinik.data.remote.ApiError error) {
        return false;
    }
    protected EditText draftField(String label, String value, int type, boolean multi, Consumer<String> changed) {
        EditText edit = field(body, label, value, type, multi);
        watch(edit, () -> changed.accept(edit.getText().toString()));
        return edit;
    }
    protected void refreshable(StateViewModel<?> model) {
        events(model);
        if (swipe == null) {
            int index = root.indexOfChild(scroll);
            android.view.ViewGroup.LayoutParams dimensions = scroll.getLayoutParams();
            root.removeView(scroll);
            swipe = new androidx.swiperefreshlayout.widget.SwipeRefreshLayout(requireContext());
            swipe.setColorSchemeColors(DEEP);
            swipe.addView(scroll);
            root.addView(swipe, index, dimensions);
            swipe.setOnChildScrollUpCallback((parent, child) -> scroll != null && scroll.canScrollVertically(-1));
        }
        androidx.swiperefreshlayout.widget.SwipeRefreshLayout target = swipe;
        target.setOnRefreshListener(model::refresh);
        model.refreshing().removeObservers(getViewLifecycleOwner());
        model.refreshing().observe(getViewLifecycleOwner(), refreshing -> target.setRefreshing(Boolean.TRUE.equals(refreshing)));
    }
    protected void refreshable(StateViewModel<?> model, Runnable refresh) {
        refreshable(model);
        swipe.setOnRefreshListener(refresh::run);
    }
    protected <T> void bind(LiveData<UiState<T>> source, Consumer<T> success, Runnable retry) {
        LinearLayout target = body;
        int baseline = target.getChildCount();
        ProgressBar progress = new ProgressBar(requireContext());
        LinearLayout.LayoutParams dimensions = new LinearLayout.LayoutParams(dp(32), dp(32));
        dimensions.gravity = Gravity.CENTER;
        source.removeObservers(getViewLifecycleOwner());
        source.observe(getViewLifecycleOwner(), state -> {
            if (target != body) return;
            target.removeView(progress);
            if (state == null) return;
            if (state.status == UiState.Status.LOADING) {
                if (retry != null) target.addView(progress, dimensions);
            }
            else if (state.status == UiState.Status.SUCCESS) {
                int position = scroll == null ? 0 : scroll.getScrollY();
                android.widget.ScrollView currentScroll = scroll;
                View focused = target.findFocus();
                int focusId = focused == null ? View.NO_ID : focused.getId();
                int selection = focused instanceof EditText ? ((EditText) focused).getSelectionStart() : -1;
                while (target.getChildCount() > baseline) target.removeViewAt(baseline);
                success.accept(state.data);
                View restored = focusId == View.NO_ID ? null : target.findViewById(focusId);
                if (restored instanceof EditText && selection >= 0) {
                    restored.requestFocus();
                    ((EditText) restored).setSelection(Math.min(selection, ((EditText) restored).length()));
                }
                if (currentScroll != null) currentScroll.post(() -> currentScroll.scrollTo(0, position));
            }
            else if (state.error.status == 401) error(state.error);
            else if (retry == null) error(state.error);
            else {
                note(target, state.error.message, "", RED_BG, RED);
                action(target, "Повторить", 1, retry);
            }
        });
    }
    protected void events(StateViewModel<?> model) {
        model.events().removeObservers(getViewLifecycleOwner());
        model.events().observe(getViewLifecycleOwner(), event -> {
            if (event == null) return;
            Action action = event.consume();
            if (action != null) handle(action);
        });
    }
    protected <T> void observe(LiveData<UiState<T>> source, Consumer<T> success, Consumer<ru.course.medklinik.data.remote.ApiError> failure) {
        source.removeObservers(getViewLifecycleOwner());
        source.observe(getViewLifecycleOwner(), state -> {
            if (state == null || state.status == UiState.Status.LOADING) return;
            if (state.status == UiState.Status.SUCCESS) success.accept(state.data);
            else if (state.error.status == 401) error(state.error);
            else failure.accept(state.error);
        });
    }
    protected void handle(Action action) {
        switch (action.target) {
            case "error": error((ru.course.medklinik.data.remote.ApiError)action.data);
            break;
            case "refreshError":
                ru.course.medklinik.data.remote.ApiError refreshError = (ru.course.medklinik.data.remote.ApiError) action.data;
                if (refreshError.status == 401) error(refreshError);
                else android.widget.Toast.makeText(requireContext(), refreshError.message, android.widget.Toast.LENGTH_LONG).show();
                break;
            case "registered": notifySaved("Пациент и карта сохранены");
                entry(this::registry);
                break;
            case "executed": notifySaved("Результат сохранён");
                entry(this::lab);
                break;
            case "hospitalSaved": notifySaved("Операция сохранена");
                entry(this::inpatients);
                break;
            case "toast": notifySaved((String)action.data);
            break;
            case "home": entry(this::home);
            break;
            case "roles": entry(this::staffRoles);
            break;
            case "staff": activeRole = app().session.activeRole().name();
            entry(this::staffHome);
            break;
            case "time": show(new TimeFragment());
            break;
            case "confirm": show(new ConfirmFragment());
            break;
            case "ticket": navigator().openRoot(TicketFragment.newInstance((Appointment)action.data, shared(BookingViewModel.class).card));
            break;
            case "finish": show(FinishVisitFragment.newInstance((Appointment)action.data));
            break;
            case "finished": notifySaved("Приём завершён");
            entry(this::day);
            break;
            case "cancelled": notifySaved("Запись отменена");
            entry(patient() ? () -> appointments(false) : this::registry);
            break;
        }
    }
    protected <T> Spinner choice(String label, List<T> values, Function<T, String> format, boolean optional) {
        List<String> labels = new ArrayList<>();
        if (optional || values.isEmpty()) labels.add(optional ? "Не выбрано" : "Нет вариантов");
        for (T value : values) labels.add(format.apply(value));
        LinearLayout c = card(body);
        label(c, label, 12, MUTED, true);
        Spinner spin = new Spinner(requireContext(), Spinner.MODE_DIALOG);
        spin.setPrompt(label);
        spin.setContentDescription(label);
        spin.setId(0x02000000 | (label.hashCode() & 0x00ffffff));
        ArrayAdapter<String> adapter = new ArrayAdapter<>(requireContext(), android.R.layout.simple_spinner_item, labels);
        adapter.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        spin.setAdapter(adapter);
        spin.setMinimumHeight(dp(44));
        add(c, spin);
        return spin;
    }
    protected <T> T selected(Spinner spinner, List<T> values) {
        int i = spinner.getSelectedItemPosition()-1;
        return i < 0 || i >= values.size() ? null : values.get(i);
    }
}
