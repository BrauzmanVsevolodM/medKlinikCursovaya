package ru.course.medklinik.ui.common;

public final class Action {
    public final String target;
    public final java.io.Serializable data;
    public Action(String target, java.io.Serializable data) {
        this.target = target;
        this.data = data;
    }
}
