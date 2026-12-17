package ru.course.medklinik.ui.common;

public interface Navigator {
    void open(androidx.fragment.app.Fragment fragment);
    void openRoot(androidx.fragment.app.Fragment fragment);
    void back();
}
