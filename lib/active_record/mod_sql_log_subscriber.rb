# frozen_string_literal: true

require 'json'
require 'active_support/log_subscriber'
require 'active_record'

module ActiveRecord
  class ModSqlLogSubscriber < ::ActiveSupport::LogSubscriber
    IGNORE_PAYLOAD_NAMES = ['SCHEMA', 'TRANSACTION', 'EXPLAIN'].freeze

    class_attribute :disable,           default: false
    class_attribute :log_level,         default: :info
    class_attribute :log_format,        default: :text
    class_attribute :target_statements, default: ['insert', 'update', 'delete', 'truncate', 'begin', 'commit', 'rollback', 'savepoint', 'release savepoint']

    def sql(event)
      return if self.disable

      payload = event.payload
      sql = payload[:sql]

      return if sql.nil?
      return if payload[:cached]
      return if IGNORE_PAYLOAD_NAMES.include?(payload[:name])
      return unless target_sql_checker.match?(sql)

      send(self.log_level) do
        binds = type_casted_binds(payload[:type_casted_binds])
        formatter.call(sql, binds)
      end
    end

    private

    def type_casted_binds(casted_binds)
      casted_binds.respond_to?(:call) ? casted_binds.call : casted_binds
    end

    def target_sql_checker
      @target_sql_checker ||= /\A\s*(#{self.target_statements.join('|')})/mi
    end

    def formatter
      @formatter ||=
        case self.log_format
        when :text
          ->(sql, binds) { binds&.empty? ? sql : "#{sql}  #{binds.inspect}" }
        when :json
          -> (sql, binds) { ::JSON.generate(sql: sql, binds: binds) }
        when :hash
          -> (sql, binds) { { sql: sql, binds: binds } }
        when ::Proc
          self.log_format
        else
          raise "Unexpected log format: #{self.log_format}"
        end
    end
  end
end
