package ru.course.medklinik.ui.common;

import android.app.AlertDialog;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout;
import android.graphics.drawable.RippleDrawable;
import android.text.InputType;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.widget.AdapterView;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;
import androidx.fragment.app.Fragment;
import androidx.lifecycle.ViewModelProvider;
import com.caverock.androidsvg.SVG;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.function.Consumer;
import ru.course.medklinik.MedApp;
import ru.course.medklinik.R;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.Diagnosis;
import ru.course.medklinik.model.Doctor;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.auth.LoginFragment;
import ru.course.medklinik.ui.auth.StaffRolesFragment;
import ru.course.medklinik.ui.booking.BookingViewModel;
import ru.course.medklinik.ui.booking.DoctorsFragment;
import ru.course.medklinik.ui.booking.TicketFragment;
import ru.course.medklinik.ui.card.HospitalHistoryFragment;
import ru.course.medklinik.ui.card.MedicalCardFragment;
import ru.course.medklinik.ui.card.OrdersFragment;
import ru.course.medklinik.ui.card.ResultFragment;
import ru.course.medklinik.ui.doctor.DayFragment;
import ru.course.medklinik.ui.doctor.VisitFragment;
import ru.course.medklinik.ui.doctor.VisitViewModel;
import ru.course.medklinik.ui.admin.AuditFragment;
import ru.course.medklinik.ui.hospital.InpatientsFragment;
import ru.course.medklinik.ui.lab.LabFragment;
import ru.course.medklinik.ui.registry.NewPatientFragment;
import ru.course.medklinik.ui.admin.OrganizationFragment;
import ru.course.medklinik.ui.profile.ProfileFragment;
import ru.course.medklinik.ui.registry.RegistryFragment;
import ru.course.medklinik.ui.patient.AppointmentsFragment;
import ru.course.medklinik.ui.patient.PatientHomeFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public abstract class UiKit extends Fragment {
    protected static final int INK = 0xff17302e, MUTED = 0xff50625f, BRAND = 0xff16745b, DEEP = 0xff14534a, CANVAS = 0xffffffff, SUBTLE = 0xfff3f6f5, LINE = 0xffdbe5e1, SOFT = 0xffdcefe5, BLUE = 0xff315f9d, BLUE_BG = 0xffe6eefb, AMBER = 0xff8a561d, AMBER_BG = 0xfffbefd9, RED = 0xffa43a38, RED_BG = 0xfffbe8e6;
    protected LinearLayout root, body, bar;
    private LinearLayout page;
    private LinearLayout content;
    private LinearLayout header, footer;
    private boolean scrollingForm;
    @Override public void onDestroyView() {
        super.onDestroyView();
        page = null;
        content = null;
        header = null;
        footer = null;
    }
    protected FrameLayout host;
    protected ScrollView scroll;
    protected SwipeRefreshLayout swipe;
    protected Account account;
    protected String activeRole = "";
    protected MedApp app() {
        return (MedApp)requireActivity().getApplication();
    }
    protected Navigator navigator() {
        return (Navigator)requireActivity();
    }
    protected boolean patient() {
        return app().session.patient();
    }
    protected void pick(Spinner spinner, Runnable change) {
        spinner.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            @Override public void onItemSelected(AdapterView<?> parent, View view, int position, long id) {
                change.run();
            }
            @Override public void onNothingSelected(AdapterView<?> parent) {
                change.run();
            }
        });
    }
    protected void back() {
        navigator().back();
    }
    protected void logout() {
        app().auth.logout();
        new ViewModelProvider(requireActivity(), app().factory).get(BookingViewModel.class).begin(null, null);
        navigator().openRoot(new LoginFragment());
    }
    private boolean rootNavigation;
    protected void go(Runnable next) {
        next.run();
    }
    protected void entry(Runnable next) {
        rootNavigation = true;
        try {
            next.run();
        }
        finally {
            rootNavigation = false;
        }
    }
    protected void show(Fragment fragment) {
        if (rootNavigation) navigator().openRoot(fragment);
        else navigator().open(fragment);
    }
    protected void home() {
        show(new PatientHomeFragment());
    }
    protected void login() {
        show(new LoginFragment());
    }
    protected void staffRoles() {
        show(new StaffRolesFragment());
    }
    protected void appointments(boolean past) {
        show(AppointmentsFragment.newInstance(past));
    }
    protected void doctors(Account card) {
        doctors(card, null);
    }
    protected void doctors(Account card, Long reschedule) {
        new ViewModelProvider(requireActivity(), app().factory).get(BookingViewModel.class).begin(card, reschedule);
        show(new DoctorsFragment());
    }
    protected void medicalCard() {
        show(new MedicalCardFragment());
    }
    protected void orders(boolean finished) {
        show(OrdersFragment.newInstance(finished));
    }
    protected void result(MedicalOrder order) {
        show(ResultFragment.newInstance(order));
    }
    protected void hospitalHistory() {
        show(new HospitalHistoryFragment());
    }
    protected void ticket(Appointment appointment, Account card) {
        show(TicketFragment.newInstance(appointment, card));
    }
    protected void visit(Appointment appointment) {
        new ViewModelProvider(requireActivity(), app().factory).get(VisitViewModel.class).begin(appointment);
        show(VisitFragment.newInstance(appointment));
    }
    protected void day() {
        show(new DayFragment());
    }
    protected void staffHome() {
        switch (activeRole) {
            case "REGISTRAR": registry();
            break;
            case "ADMIN": organization(false);
            break;
            case "LAB": lab();
            break;
            default: day();
        }
    }
    protected void profile() {
        show(new ProfileFragment());
    }
    protected void registry() {
        show(new RegistryFragment());
    }
    protected void newPatient() {
        show(new NewPatientFragment());
    }
    protected void inpatients() {
        show(new InpatientsFragment());
    }
    protected void organization(boolean employees) {
        show(OrganizationFragment.newInstance(employees));
    }
    protected void audit() {
        show(new AuditFragment());
    }
    protected void lab() {
        show(new LabFragment());
    }
    protected static String val(EditText edit) {
        return edit.getText().toString().trim();
    }
    protected static String name(Account a) {
        return a == null ? "" : a.fullName();
    }
    protected static String name(Doctor a) {
        return a.fullName();
    }
    protected static String name(Appointment a) {
        return a.fullName();
    }
    protected static String name(Diagnosis a) {
        return a.fullName();
    }
    protected static String name(MedicalOrder a) {
        return a.fullName();
    }
    protected int dp(float v) {
        return Math.round(v*getResources().getDisplayMetrics().density);
    }
    protected LinearLayout column() {
        LinearLayout l = new LinearLayout(requireContext());
        l.setOrientation(LinearLayout.VERTICAL);
        return l;
    }
    protected LinearLayout row() {
        LinearLayout l = new LinearLayout(requireContext());
        l.setGravity(Gravity.CENTER_VERTICAL);
        return l;
    }
    protected void add(LinearLayout parent, View child) {
        parent.addView(child, new LinearLayout.LayoutParams(-1, -2));
    }
    protected void weight(LinearLayout parent, View child) {
        parent.addView(child, new LinearLayout.LayoutParams(0, -2, 1));
    }
    protected void pad(View v, int horizontal, int vertical) {
        v.setPadding(dp(horizontal), dp(vertical), dp(horizontal), dp(vertical));
    }
    protected void space(LinearLayout p, int size) {
        add(p, new View(requireContext()));
        View v = p.getChildAt(p.getChildCount()-1);
        v.getLayoutParams().height = dp(size);
    }
    protected void gap(LinearLayout p, int size) {
        p.addView(new View(requireContext()), new LinearLayout.LayoutParams(dp(size), 1));
    }
    protected GradientDrawable shape(int color, int border, int radius) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(color);
        bg.setCornerRadius(dp(radius));
        if (border!=0)bg.setStroke(dp(1), border);
        return bg;
    }
    protected TextView text(String content, int size, int color, boolean bold) {
        TextView t = new TextView(requireContext());
        t.setText(content);
        t.setTextSize(size);
        t.setTextColor(color);
        t.setTypeface(Typeface.create(bold?"sans-serif-medium":"sans-serif", Typeface.NORMAL));
        t.setIncludeFontPadding(true);
        return t;
    }
    protected void label(LinearLayout p, String s, int size, int color, boolean bold) {
        add(p, text(s, size, color, bold));
    }
    protected void heading(LinearLayout p, String s) {
        space(p, 10);
        label(p, s, 17, INK, true);
        space(p, 10);
    }
    protected void divider(LinearLayout p) {
        View v = new View(requireContext());
        v.setBackgroundColor(LINE);
        p.addView(v, new LinearLayout.LayoutParams(-1, dp(1)));
    }
    protected void click(View view, Runnable command) {
        view.setOnClickListener(v->command.run());
        view.setFocusable(true);
    }
    protected ImageView icon(String file, int tint, String description) {
        ImageView view = new ImageView(requireContext());
        view.setContentDescription(description);
        try(var stream = requireContext().getAssets().open("icons/"+file+".svg")) {
            SVG svg = SVG.getFromInputStream(stream);
            Bitmap bitmap = Bitmap.createBitmap(dp(32), dp(32), Bitmap.Config.ARGB_8888);
            svg.setDocumentWidth(dp(32));
            svg.setDocumentHeight(dp(32));
            svg.renderToCanvas(new Canvas(bitmap));
            view.setImageBitmap(bitmap);
            view.setColorFilter(tint);
        }
        catch (Exception ignored) {
            view.setImageResource(android.R.drawable.ic_menu_info_details);
            view.setColorFilter(tint);
        }
        return view;
    }
    protected TextView button(String s, int tone, Runnable action) {
        int bg = tone==0?BRAND:tone==1?CANVAS:tone==2?SOFT:RED_BG;
        int fg = tone==0?CANVAS:tone==3?RED:INK;
        TextView v = text(s, 14, fg, true);
        v.setGravity(Gravity.CENTER);
        v.setMinHeight(dp(48));
        pad(v, 12, 10);
        v.setBackground(new RippleDrawable(ColorStateList.valueOf(0x3016745b), shape(bg, tone==1?LINE:0, 8), shape(Color.WHITE, 0, 8)));
        v.setAccessibilityDelegate(new View.AccessibilityDelegate() {
            @Override public void onInitializeAccessibilityNodeInfo(View host, android.view.accessibility.AccessibilityNodeInfo info) {
                super.onInitializeAccessibilityNodeInfo(host, info);
                info.setClassName("android.widget.Button");
            }
        });
        click(v, action);
        return v;
    }
    protected void action(LinearLayout p, String label, int tone, Runnable r) {
        add(p, button(label, tone, r));
        space(p, 10);
    }
    protected void footer(String label, Runnable command) {
        LinearLayout f = column();
        pad(f, 20, 8);
        add(f, button(label, 0, command));
        removeFooter();
        footer = f;
        if (scrollingForm) add(content, f);
        else root.addView(f, root.getChildCount()-(bar==null?0:1));
    }
    protected void removeFooter() {
        if (footer != null && footer.getParent() != null) ((android.view.ViewGroup)footer.getParent()).removeView(footer);
        footer = null;
    }
    private void scrollHeaderWithForm() {
        if (scrollingForm || !landscape()) return;
        scrollingForm = true;
        if (header == null) return;
        root.removeView(header);
        content.addView(header, 0, new LinearLayout.LayoutParams(-1, -2));
    }
    protected LinearLayout card(LinearLayout parent) {
        return card(parent, CANVAS);
    }
    protected LinearLayout card(LinearLayout parent, int bg) {
        LinearLayout c = column();
        pad(c, 14, 12);
        c.setBackground(shape(bg, bg==CANVAS?LINE:0, 8));
        add(parent, c);
        space(parent, 12);
        return c;
    }
    protected void fact(LinearLayout p, String key, String value) {
        LinearLayout l = row();
        TextView k = text(key, 13, MUTED, false), v = text(value, 14, INK, true);
        v.setGravity(Gravity.END);
        l.addView(k, new LinearLayout.LayoutParams(0, -2, 0.44f));
        l.addView(v, new LinearLayout.LayoutParams(0, -2, 0.56f));
        add(p, l);
        space(p, 6);
    }
    protected void note(LinearLayout p, String title, String sub, int bg, int color) {
        LinearLayout c = card(p, bg);
        label(c, title, 14, color, true);
        if (!sub.isEmpty()) {
            space(c, 4);
            label(c, sub, 13, MUTED, false);
        }
    }
    protected void person(LinearLayout parent, String name, String detail) {
        LinearLayout l = row();
        TextView avatar = text(initials(name), 15, DEEP, true);
        avatar.setGravity(Gravity.CENTER);
        avatar.setBackground(shape(SOFT, 0, 24));
        l.addView(avatar, new LinearLayout.LayoutParams(dp(42), dp(42)));
        gap(l, 12);
        LinearLayout content = column();
        weight(l, content);
        label(content, name, 15, INK, true);
        if (!detail.isEmpty())label(content, detail, 13, MUTED, false);
        add(parent, l);
    }
    protected void segment(LinearLayout p, String[] labels, int active, Consumer<Integer> pick) {
        LinearLayout r = row();
        pad(r, 4, 4);
        r.setBackground(shape(SUBTLE, 0, 8));
        for (int i = 0;i<labels.length;i++) {
            int index = i;
            TextView v = text(labels[i], 13, i==active?DEEP:MUTED, i==active);
            v.setGravity(Gravity.CENTER);
            v.setMinHeight(dp(42));
            pad(v, 4, 5);
            if (i==active)v.setBackground(shape(CANVAS, 0, 6));
            weight(r, v);
            v.setSelected(i==active);
            click(v, ()->pick.accept(index));
        }
        add(p, r);
        space(p, 14);
    }
    protected EditText field(LinearLayout p, String name, String value, int type, boolean multi) {
        if (p == body) scrollHeaderWithForm();
        LinearLayout frame = column();
        pad(frame, 12, 6);
        frame.setBackground(shape(CANVAS, LINE, 8));
        label(frame, name, 12, MUTED, true);
        EditText edit = new EditText(requireContext());
        edit.setId(0x01000000 | (name.hashCode() & 0x00ffffff));
        edit.setTextSize(15);
        edit.setTextColor(INK);
        edit.setHint(name);
        edit.setContentDescription(name);
        edit.setInputType(type|(multi?InputType.TYPE_TEXT_FLAG_MULTI_LINE:0));
        edit.setImeOptions(android.view.inputmethod.EditorInfo.IME_FLAG_NO_EXTRACT_UI | android.view.inputmethod.EditorInfo.IME_FLAG_NO_FULLSCREEN);
        edit.setText(value);
        edit.setSingleLine(!multi);
        edit.setBackgroundColor(Color.TRANSPARENT);
        edit.setPadding(0, dp(3), 0, dp(2));
        edit.setMinHeight(dp(multi?52:32));
        add(frame, edit);
        add(p, frame);
        space(p, 10);
        return edit;
    }
    protected void screen(String title, boolean showBack, String nav) {
        root = column();
        root.setBackgroundColor(CANVAS);
        root.setFocusableInTouchMode(true);
        page = landscape() ? row() : column();
        page.setGravity(Gravity.NO_GRAVITY);
        page.setBackgroundColor(CANVAS);
        page.setOnApplyWindowInsetsListener((v, insets)-> {
            if (android.os.Build.VERSION.SDK_INT>=30) {
                var x = insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());
                var ime = insets.getInsets(WindowInsets.Type.ime());
                v.setPadding(x.left, x.top, x.right, Math.max(x.bottom, ime.bottom));
            }
            else v.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(), insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom());
            return insets;
        });
        header = null;
        footer = null;
        scrollingForm = false;
        if (!title.isEmpty()) {
            header = row();
            pad(header, 20, 6);
            header.setMinimumHeight(dp(56));
            header.setBackgroundColor(SUBTLE);
            if (showBack) {
                ImageView b = icon("back", INK, "Назад");
                pad(b, 8, 8);
                header.addView(b, new LinearLayout.LayoutParams(dp(44), dp(44)));
                click(b, this::back);
                gap(header, 6);
            }
            weight(header, text(title, 20, INK, true));
            add(root, header);
        }
        scroll = new ScrollView(requireContext());
        swipe = null;
        scroll.setFillViewport(false);
        scroll.setClipToPadding(false);
        scroll.setVerticalScrollBarEnabled(false);
        body = column();
        body.setPadding(dp(20), dp(14), dp(20), dp(20));
        content = column();
        add(content, body);
        scroll.addView(content);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        bar = null;
        if (!nav.isEmpty()) {
            if (landscape()) rail(nav);
            else nav(nav);
        }
        page.addView(root, landscape() ? new LinearLayout.LayoutParams(0, -1, 1) : new LinearLayout.LayoutParams(-1, -1));
        host.removeAllViews();
        host.addView(page);
        page.requestApplyInsets();
    }
    private boolean landscape() {
        return getResources().getConfiguration().orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE;
    }
    private void rail(String selected) {
        LinearLayout links = column();
        links.setGravity(Gravity.CENTER_VERTICAL);
        pad(links, 4, 8);
        navItems(links, selected);
        ScrollView panel = new ScrollView(requireContext());
        panel.setFillViewport(true);
        panel.setVerticalScrollBarEnabled(false);
        panel.addView(links);
        page.addView(panel, new LinearLayout.LayoutParams(dp(88), -1));
        View line = new View(requireContext());
        line.setBackgroundColor(LINE);
        page.addView(line, new LinearLayout.LayoutParams(dp(1), -1));
    }
    protected void nav(String selected) {
        bar = column();
        divider(bar);
        LinearLayout links = row();
        pad(links, 8, 6);
        navItems(links, selected);
        add(bar, links);
        add(root, bar);
    }
    private void navItems(LinearLayout links, String selected) {
        if (patient()) {
            navItem(links, "Главная", "home", selected, this::home);
            navItem(links, "Записи", "calendar", selected, ()->appointments(false));
            navItem(links, "Медкарта", "file", selected, this::medicalCard);
            navItem(links, "Профиль", "user", selected, this::profile);
        }
        else {
            navItem(links, activeRole.equals("REGISTRAR")?"Регистратура":activeRole.equals("ADMIN")?"Организация":"День", "calendar", selected, this::staffHome);
            if (!activeRole.equals("LAB"))navItem(links, "Пациенты", "hospital", selected, this::inpatients);
            if (activeRole.equals("LAB"))navItem(links, "Задания", "clipboard", selected, this::lab);
            navItem(links, "Кабинет", "user", selected, this::staffRoles);
        }
    }
    protected void navItem(LinearLayout parent, String title, String key, String active, Runnable target) {
        boolean on = key.equals(active);
        LinearLayout tile = column();
        tile.setGravity(Gravity.CENTER);
        tile.setMinimumHeight(dp(48));
        LinearLayout symbol = row();
        symbol.setGravity(Gravity.CENTER);
        if (on)symbol.setBackground(shape(SOFT, 0, 8));
        symbol.addView(icon(key, on?DEEP:MUTED, null), new LinearLayout.LayoutParams(dp(20), dp(20)));
        tile.addView(symbol, new LinearLayout.LayoutParams(dp(50), dp(25)));
        TextView l = text(title, 10, on?DEEP:MUTED, on);
        l.setGravity(Gravity.CENTER);
        add(tile, l);
        tile.setContentDescription(title);
        tile.setSelected(on);
        if (parent.getOrientation() == LinearLayout.VERTICAL) {
            pad(tile, 0, 6);
            add(parent, tile);
        }
        else weight(parent, tile);
        click(tile, ()->entry(target));
    }
    protected void empty(String title, String message) {
        note(body, title, message, SUBTLE, MUTED);
    }
    protected void notifySaved(String s) {
        Toast.makeText(requireContext(), s, Toast.LENGTH_SHORT).show();
    }
    protected View tile(String title, String subtitle, String asset, int bg, int fg, Runnable run) {
        LinearLayout c = column();
        pad(c, 10, 10);
        c.setMinimumHeight(dp(108));
        c.setBackground(shape(CANVAS, LINE, 8));
        LinearLayout badge = row();
        badge.setGravity(Gravity.CENTER);
        badge.setBackground(shape(bg, 0, 8));
        badge.addView(icon(asset, fg, null), new LinearLayout.LayoutParams(dp(20), dp(20)));
        c.addView(badge, new LinearLayout.LayoutParams(dp(35), dp(35)));
        space(c, 5);
        label(c, title, 15, INK, true);
        label(c, subtitle, 12, MUTED, false);
        click(c, run);
        return c;
    }
    protected void datePicker(LinearLayout host, LocalDate date, Consumer<LocalDate> pick) {
        space(host, 12);
        LinearLayout r = row();
        TextView prev = button("‹", 1, ()->pick.accept(date.minusDays(1))), next = button("›", 1, ()->pick.accept(date.plusDays(1)));
        prev.setContentDescription("Предыдущий день");
        next.setContentDescription("Следующий день");
        r.addView(prev, new LinearLayout.LayoutParams(dp(46), -2));
        gap(r, 8);
        weight(r, button(DATE.format(date), 1, ()->new android.app.DatePickerDialog(requireContext(), (v, y, m, d)->pick.accept(LocalDate.of(y, m+1, d)), date.getYear(), date.getMonthValue()-1, date.getDayOfMonth()).show()));
        gap(r, 8);
        r.addView(next, new LinearLayout.LayoutParams(dp(46), -2));
        add(host, r);
        space(host, 8);
        LinearLayout week = row();
        LocalDate monday = date.minusDays(date.getDayOfWeek().getValue()-1L);
        for (int i = 0;i<7;i++) {
            LocalDate day = monday.plusDays(i);
            boolean selected = day.equals(date);
            LinearLayout cell = column();
            pad(cell, 0, 6);
            cell.setGravity(Gravity.CENTER);
            if (selected)cell.setBackground(shape(BRAND, 0, 7));
            TextView weekday = text(DateTimeFormatter.ofPattern("EE", RU).format(day), 11, selected?CANVAS:MUTED, false);
            TextView number = text(Integer.toString(day.getDayOfMonth()), 15, selected?CANVAS:INK, true);
            weekday.setGravity(Gravity.CENTER);
            number.setGravity(Gravity.CENTER);
            cell.addView(weekday, new LinearLayout.LayoutParams(-1, -2));
            cell.addView(number, new LinearLayout.LayoutParams(-1, -2));
            cell.setSelected(selected);
            cell.setContentDescription(DATE.format(day));
            if (i>0)gap(week, 4);
            weight(week, cell);
            click(cell, ()->pick.accept(day));
        }
        add(host, week);
        space(host, 8);
    }
    protected void watch(EditText edit, Runnable r) {
        edit.addTextChangedListener(new android.text.TextWatcher() {
            public void beforeTextChanged(CharSequence a, int b, int c, int d) {
            }
            public void onTextChanged(CharSequence a, int b, int c, int d) {
                r.run();
            }
            public void afterTextChanged(android.text.Editable e) {
            }
        });
    }
    protected LinearLayout metric(String value, String title, int bg, int color) {
        LinearLayout c = column();
        pad(c, 11, 11);
        c.setBackground(shape(bg, 0, 8));
        label(c, value.isEmpty()?"—":value, 22, color, true);
        label(c, title, 11, MUTED, false);
        return c;
    }
    protected void confirmAction(String message, Runnable r) {
        new AlertDialog.Builder(requireContext()).setMessage(message).setNegativeButton("Назад", null).setPositiveButton("Подтвердить", (d, w)->r.run()).show();
    }
}
