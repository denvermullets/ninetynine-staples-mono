module ApplicationHelper
  MANA_SYMBOLS = {
    'W' => 'ms-w', 'U' => 'ms-u', 'B' => 'ms-b', 'R' => 'ms-r', 'G' => 'ms-g', 'C' => 'ms-c', 'X' => 'ms-x',
    'W/P' => 'ms-wp', 'U/P' => 'ms-up', 'B/P' => 'ms-bp', 'R/P' => 'ms-rp', 'G/P' => 'ms-gp', 'S' => 'ms-s',
    'E' => 'ms-e', 'W/U' => 'ms-wu', 'W/B' => 'ms-wb', 'U/B' => 'ms-ub', 'U/R' => 'ms-ur', 'B/R' => 'ms-br',
    'B/G' => 'ms-bg', 'R/W' => 'ms-rw', 'R/G' => 'ms-rg', 'G/W' => 'ms-gw', 'G/U' => 'ms-gu', '2/W' => 'ms-2w',
    '2/U' => 'ms-2u', '2/B' => 'ms-2b', '2/R' => 'ms-2r', '2/G' => 'ms-2g', 'W/U/P' => 'ms-wup', 'W/B/P' => 'ms-wbp',
    'U/B/P' => 'ms-ubp', 'U/R/P' => 'ms-urp', 'B/R/P' => 'ms-brp', 'B/G/P' => 'ms-bgp', 'R/W/P' => 'ms-rwp',
    'R/G/P' => 'ms-rgp', 'G/W/P' => 'ms-gwp', 'G/U/P' => 'ms-gup',
    '0' => 'ms-0', '1' => 'ms-1', '2' => 'ms-2', '3' => 'ms-3', '4' => 'ms-4',
    '5' => 'ms-5', '6' => 'ms-6', '7' => 'ms-7', '8' => 'ms-8', '9' => 'ms-9',
    '10' => 'ms-10', '11' => 'ms-11', '12' => 'ms-12', '13' => 'ms-13', '14' => 'ms-14',
    '15' => 'ms-15', '16' => 'ms-16', '17' => 'ms-17', '18' => 'ms-18', '19' => 'ms-19'
  }.freeze

  def mana_symbols(mana_cost)
    return if mana_cost.nil?

    # scan extracts all the contents between {} as individual symbols
    mana_cost.scan(/\{(.*?)\}/).map do |symbol|
      # scan returns an array of arrays
      symbol = symbol.first
      # in case i'm missing a code we will try to display it
      css_class = MANA_SYMBOLS[symbol] || "ms ms-#{symbol.downcase}"
      "<i class='no-tailwind ms ms-cost ml-0 #{css_class}'></i>"
    end.join.html_safe
  end

  # Parse card text and replace {X} mana symbols with icons
  def card_text_with_symbols(text)
    return if text.nil?

    # Replace each {X} with the corresponding mana symbol icon
    result = text.gsub(/\{(.*?)\}/) do |_match|
      symbol = ::Regexp.last_match(1)
      css_class = MANA_SYMBOLS[symbol] || "ms ms-#{symbol.downcase}"
      "<i class='no-tailwind ms ms-cost ml-0 #{css_class}' style='font-size: 0.875rem;'></i>"
    end

    result.html_safe
  end

  def nav_item_classes(*routes)
    base_classes = 'px-4 py-2 rounded-3xl text-nav-text'
    active_classes = 'border-nav-text border'

    # add the active classes if the current request path matches any of the provided routes
    is_active = routes.any? do |route|
      (request.path == '/' && route == '/boxsets') || request.path.include?(route)
    end

    is_active ? "#{base_classes} #{active_classes}" : "#{base_classes} border-transparent"
  end

  def price_trend_class(trend)
    case trend
    when 'up'
      'text-green-500'
    when 'down'
      'text-red-500'
    else
      '' # default color from parent
    end
  end

  def current_user_admin?
    current_user&.role.to_i == 9001
  end

  # Returns 'text-foreground' for light backgrounds, 'text-white' for dark backgrounds
  def tag_text_color_class(hex_color)
    color_is_light?(hex_color) ? 'text-foreground' : 'text-white'
  end

  # Calculate relative luminance to determine if color is light or dark
  def color_is_light?(hex_color)
    return false if hex_color.blank?

    # Remove # if present
    hex = hex_color.delete('#')
    return false unless hex.match?(/\A[0-9A-Fa-f]{6}\z/)

    r, g, b = hex.scan(/../).map { |c| c.to_i(16) / 255.0 }

    # Calculate relative luminance using sRGB formula
    [r, g, b].map! { |c| c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4 }
    luminance = (0.2126 * r) + (0.7152 * g) + (0.0722 * b)

    # Return true if luminance is above threshold (light color)
    luminance > 0.5
  end

  def bracket_badge_classes(level)
    case level
    when 1 then 'bg-green-500/20 text-green-400'
    when 2 then 'bg-blue-500/20 text-blue-400'
    when 3 then 'bg-amber-500/20 text-amber-400'
    when 4 then 'bg-red-500/20 text-red-400'
    when 5 then 'bg-purple-500/20 text-purple-400'
    else 'bg-grey-text/20 text-grey-text'
    end
  end

  def bracket_text_class(level)
    case level
    when 1 then 'text-green-400'
    when 2 then 'text-blue-400'
    when 3 then 'text-amber-400'
    when 4 then 'text-red-400'
    when 5 then 'text-purple-400'
    else 'text-grey-text'
    end
  end

  def column_visible?(column_key, view = nil)
    return true unless current_user

    current_user.column_visible?(column_key, view)
  end
end
