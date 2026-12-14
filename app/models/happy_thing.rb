# frozen_string_literal: true

# == Schema Information
#
# Table name: happy_things
#
#  id             :bigint           not null, primary key
#  title          :string           not null
#  body           :text
#  status         :integer
#  user_id        :bigint           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  start_time     :datetime
#  place          :string
#  latitude       :float
#  longitude      :float
#  category_id    :bigint
#  share_location :boolean
#
class HappyThing < ApplicationRecord
  include HappyThingSearch

  geocoded_by :place

  belongs_to :user
  belongs_to :category
  has_many :comments, dependent: :destroy
  has_many :happy_thing_user_shares, dependent: :destroy
  has_many :shared_users, through: :happy_thing_user_shares, source: :friend
  has_many :happy_thing_group_shares, dependent: :destroy
  has_many :shared_groups, through: :happy_thing_group_shares, source: :group
  has_one_attached :photo

  validates :title, presence: true
  validates :start_time, presence: true

  scope :visible_to, lambda { |user|
    owned       = where(user_id: user.id)
    no_shares   = where.not(id: HappyThingUserShare.select(:happy_thing_id))
                       .where.not(id: HappyThingGroupShare.select(:happy_thing_id))
    user_shared = where(id: HappyThingUserShare.where(friend_id: user.id).select(:happy_thing_id))
    group_ids   = GroupMembership.where(friend_id: user.id).select(:group_id)
    grp_shared  = where(id: HappyThingGroupShare.where(group_id: group_ids).select(:happy_thing_id))

    owned.or(no_shares).or(user_shared).or(grp_shared)
  }

  # --- Dates ---

  YEAR_SQL = 'extract(year from happy_things.start_time)'

  # The same day and month as the given date, in the years before it
  scope :on_this_day_in_past_years, lambda { |date|
    where('extract(month from start_time) = ? AND extract(day from start_time) = ?', date.month, date.day)
      .where("#{YEAR_SQL} < ?", date.year)
  }

  scope :in_year, ->(year) { where("#{YEAR_SQL} = ?", year) }

  # A HappyThing that is only "Nein" is how some people say they are having a rough time,
  # so it is left out when we look for something nice to read again on a rough day
  ROUGH_DAY_ONLY_PATTERN = '^\\s*nein[[:punct:][:space:]]*$'
  scope :comforting, -> { where.not('happy_things.title ~* ?', ROUGH_DAY_ONLY_PATTERN) }

  # The years that have HappyThings in this list, newest first, for example [2025, 2023]
  def self.years
    distinct.pluck(Arel.sql(YEAR_SQL)).map(&:to_i).sort.reverse
  end

  before_validation :set_default_category, on: :create
  after_validation :geocode, if: -> { will_save_change_to_place? && !Rails.env.test? && geocoding_enabled? }
  after_create :check_happy_things_count

  attr_accessor :shared_with_ids

  def self.geocoded_markers
    geocoded.select(:latitude, :longitude).map do |ht|
      { lat: ht.latitude, lng: ht.longitude }
    end
  end

  def add_start_time_to_happy_thing
    self.start_time ||= Time.zone.now
  end

  def calculate_and_set_start_time(user)
    server_time = Time.zone.now
    return server_time unless user.timezone.present?

    user_time = Time.zone.now.in_time_zone(user.timezone)
    timezone_offset = server_time.utc_offset - user_time.utc_offset

    self.start_time = server_time - timezone_offset
  end

  private

  def set_default_category
    self.category ||= Category.find_by(name: 'General')
  end

  def check_happy_things_count
    today_count = user.happy_things.where(start_time: Time.zone.today.all_day).count
    return unless today_count == 5
    return if user.friends_notified_today?

    notify_friends_about_happy_things
  end

  def notify_friends_about_happy_things
    user.friends_with_email_opt_in.find_each do |friend|
      UserMailer.happy_things_notification(friend).deliver_later
    end
    user.mark_friends_notified_today!
  end

  def geocoding_enabled?
    return false if Rails.env.test? || ENV['GEOCODER_API_KEY'].blank?

    true
  end
end
