# page[number] (default 1) and page[size] (default 25, capped at 100); nonsense falls back to the defaults.
# See "Pagination" in docs/api_conventions.md.
module Paginatable
  DEFAULT_PAGE_SIZE = 25
  MAX_PAGE_SIZE = 100
  MAX_PAGE_NUMBER = 1_000_000

  private

  # -> [page of the relation, meta hash]
  def paginate(relation)
    page = page_param(:number, MAX_PAGE_NUMBER) || 1
    size = page_param(:size, MAX_PAGE_SIZE, cap: true) || DEFAULT_PAGE_SIZE
    [ relation.offset((page - 1) * size).limit(size), { page: page, size: size, total: relation.count } ]
  end

  def page_param(name, max, cap: false)
    raw = params[:page]
    value = Integer(raw[name].to_s, 10, exception: false) if raw.respond_to?(:key?)
    return nil unless value&.positive?

    cap ? [ value, max ].min : (value <= max ? value : nil)
  end
end
