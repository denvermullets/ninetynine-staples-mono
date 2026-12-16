module ViewportHelper
  # Tailwind's min-width breakpoints, in px
  BREAKPOINTS = { md: 768, lg: 1024 }.freeze

  # Which of a page's two card lists to render: the mobile cards below the breakpoint, the desktop
  # table at or above it. Hiding the other with CSS still builds and sends it, so this reads the
  # viewport_width cookie (set by the viewport Stimulus controller) to skip it. With no cookie yet,
  # render both and let CSS choose, as before.
  def card_list_layouts(breakpoint)
    width = Integer(cookies[:viewport_width], exception: false)
    return %i[mobile desktop] if width.nil? || width <= 0

    width >= BREAKPOINTS.fetch(breakpoint) ? [:desktop] : [:mobile]
  end

  def card_lists_data(breakpoint, layouts)
    {
      controller: 'card-lists',
      card_lists_breakpoint_value: BREAKPOINTS.fetch(breakpoint),
      card_lists_rendered_value: layouts.one? ? layouts.first : 'both'
    }
  end
end
