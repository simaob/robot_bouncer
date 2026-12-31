class Message
  include ActiveModel::Model

  attr_accessor :name

  def save
    valid?
  end
end
