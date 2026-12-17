package ru.course.medklinik.ui.booking;

import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;
import ru.course.medklinik.model.Slot;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class TimeFragment extends BaseFragment {
    @Override protected void render() {
        BookingViewModel model = shared(BookingViewModel.class);
        events(model);
        if (model.doctor==null) {
            back();
            return;
        }
        screen("Дата и время", true, "");
        refreshable(model, model::refreshSlots);
        label(body, "02 / 03  ВЫБОР ВРЕМЕНИ", 12, BRAND, true);
        space(body, 12);
        person(body, name(model.doctor), model.doctor.specialty+" · 30 минут");
        datePicker(body, model.day, d-> {
            model.chooseDay(d);
            render();
        });
        bind(model.slots(), slots-> {
            if (!model.canContinue()) {
                removeFooter();
                empty("Свободного времени нет", "Выберите другой день");
                return;
            }
            footer("Продолжить", model::continueBooking);
            List<TextView> options = new ArrayList<>();
            List<String> values = new ArrayList<>();
            for (boolean morning:new boolean[] {
                true, false
            }) {
                List<Slot> group = model.group(slots, morning);
                if (group.isEmpty())continue;
                heading(body, morning?"Утро":"День");
                for (int i = 0;i<group.size();i+=4) {
                    LinearLayout line = row();
                    for (int j = i;j<Math.min(i+4, group.size());j++) {
                        if (j>i)gap(line, 7);
                        Slot selectedSlot = group.get(j);
                        String start = selectedSlot.starts_at;
                        TextView slot = button(clock(start), 1, ()-> {
                        });
                        slot.setMinHeight(dp(44));
                        pad(slot, 2, 7);
                        options.add(slot);
                        values.add(start);
                        weight(line, slot);
                        boolean restored = model.slot!=null&&model.slot.starts_at.equals(start);
                        slot.setBackground(shape(restored?BRAND:CANVAS, LINE, 7));
                        slot.setTextColor(restored?CANVAS:INK);
                        slot.setSelected(restored);
                        click(slot, ()-> {
                            model.slot = selectedSlot;
                            for (int k = 0;k<options.size();k++) {
                                boolean selected = start.equals(values.get(k));
                                options.get(k).setBackground(shape(selected?BRAND:CANVAS, LINE, 7));
                                options.get(k).setTextColor(selected?CANVAS:INK);
                                options.get(k).setSelected(selected);
                            }
                        });
                    }
                    for (int j = group.size()-i;j<4;j++) {
                        gap(line, 7);
                        weight(line, new View(requireContext()));
                    }
                    add(body, line);
                    space(body, 7);
                }
            }

        }, this::render);
        model.refreshSlots();
    }
}
