# Answers every path and method the API doesn't define, after the token check,
# so unknown URLs get the same JSON errors as the rest of the API.
class ErrorsController < ApplicationController
  def not_found
    render_error("Not found", :not_found)
  end
end
