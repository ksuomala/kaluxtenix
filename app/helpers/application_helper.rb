module ApplicationHelper
  def nav_link(label, path, *controllers)
    link_to label, path, aria: { current: ("page" if controller_name.in?(controllers)) }
  end

  def check_icon(size: 24)
    tag.svg(tag.path(d: "M5 12.5l5 5L19.5 7"), class: "icon", width: size, height: size, viewBox: "0 0 24 24", aria: { hidden: true })
  end
end
