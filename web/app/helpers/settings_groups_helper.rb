# Ledger settings menu (household_settings/_layout): the heading of one group of sections, a button that
# folds or opens it (settings_groups_controller.js). While folded it shows how many sections it holds.
# place is "menu" (the desktop menu) or "list" (the phone list under General), so each has its own ids
module SettingsGroupsHelper
  # Hover on the settings menu, its headings and the overview tiles: a soft amber cream in light mode; in dark
  # mode a lighter shade of the page with the words in soft gold (amber fills turn muddy brown on dark)
  SETTINGS_HOVER = "hover:bg-amber-50 dark:hover:bg-mauve-200 dark:hover:text-amber-700".freeze

  def settings_group_heading(key, label, count, open, place)
    chevron = tag.svg(tag.path(d: "M6 9l6 6 6-6"), class: "h-4 w-4 transition-transform #{'-rotate-90' unless open}",
                      viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "2.4",
                      "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": "true",
                      data: { settings_groups_target: "chevron", key: })
    badge = tag.span(count, class: "rounded-full bg-gray-200 px-1.5 text-[11px] tracking-normal text-gray-700 #{'hidden' if open}",
                            data: { settings_groups_target: "count", key: })
    tag.button(safe_join([ tag.span(label), badge, tag.span(chevron, class: "ml-auto") ]),
               type: "button", id: "settings-group-#{key}-#{place}", "aria-expanded": open.to_s,
               "aria-controls": "settings-items-#{key}-#{place}",
               data: { action: "settings-groups#toggle", settings_groups_key_param: key, settings_groups_target: "heading", key:, testid: "settings-group" },
               class: "mt-1 flex w-full cursor-pointer items-center gap-2 rounded-lg px-3 py-1.5 text-xs font-bold tracking-wide text-gray-600 uppercase #{SETTINGS_HOVER}")
  end
end
